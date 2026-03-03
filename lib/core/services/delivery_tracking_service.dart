import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';

/// Service de suivi de livraison en temps réel
class DeliveryTrackingService {
  final _supabase = Supabase.instance.client;
  
  StreamSubscription<List<Map<String, dynamic>>>? _trackingSubscription;
  Timer? _locationUpdateTimer;
  
  /// Écouter les mises à jour de position du livreur pour une commande
  Stream<Map<String, dynamic>?> trackDelivery(String orderId) {
    return _supabase
        .from('delivery_assignments')
        .stream(primaryKey: ['id'])
        .eq('order_id', orderId)
        .map((data) => data.isNotEmpty ? data.first : null);
  }
  
  /// Obtenir les détails d'une assignation de livraison
  Future<Map<String, dynamic>?> getDeliveryAssignment(String orderId) async {
    try {
      final response = await _supabase
          .from('delivery_assignments')
          .select('*, delivery_person:delivery_persons(*, user:users(full_name, phone))')
          .eq('order_id', orderId)
          .maybeSingle();
      return response;
    } catch (e) {
      debugPrint('Error getting delivery assignment: $e');
      return null;
    }
  }
  
  /// Mettre à jour la position du livreur (appelé par le livreur)
  Future<void> updateDeliveryPersonLocation(String deliveryPersonId, double lat, double lng) async {
    try {
      // Mettre à jour la position dans delivery_persons
      await _supabase.from('delivery_persons').update({
        'current_latitude': lat,
        'current_longitude': lng,
        'last_location_update': DateTime.now().toIso8601String(),
      }).eq('id', deliveryPersonId);
      
      // Mettre à jour la position dans toutes les livraisons en cours
      await _supabase.from('delivery_assignments').update({
        'current_latitude': lat,
        'current_longitude': lng,
        'last_location_update': DateTime.now().toIso8601String(),
      })
      .eq('delivery_person_id', deliveryPersonId)
      .inFilter('status', ['assigned', 'going_to_pickup', 'at_pickup', 'picked_up', 'in_transit', 'at_delivery']);
      
    } catch (e) {
      debugPrint('Error updating location: $e');
    }
  }
  
  /// Démarrer le suivi de position pour un livreur
  Future<void> startLocationTracking(String deliveryPersonId) async {
    // Vérifier les permissions
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Permissions de localisation refusées');
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Permissions de localisation refusées définitivement');
    }
    
    // Mettre à jour la position toutes les 10 secondes
    _locationUpdateTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        await updateDeliveryPersonLocation(
          deliveryPersonId, 
          position.latitude, 
          position.longitude,
        );
      } catch (e) {
        debugPrint('Error getting position: $e');
      }
    });
  }
  
  /// Arrêter le suivi de position
  void stopLocationTracking() {
    _locationUpdateTimer?.cancel();
    _locationUpdateTimer = null;
  }
  
  /// Mettre à jour le statut de la livraison
  Future<void> updateDeliveryStatus(String assignmentId, String status) async {
    final updates = <String, dynamic>{
      'status': status,
    };
    
    // Ajouter les timestamps selon le statut
    switch (status) {
      case 'assigned':
        updates['assigned_at'] = DateTime.now().toIso8601String();
        break;
      case 'picked_up':
        updates['picked_up_at'] = DateTime.now().toIso8601String();
        break;
      case 'delivered':
        updates['delivered_at'] = DateTime.now().toIso8601String();
        break;
    }
    
    await _supabase.from('delivery_assignments').update(updates).eq('id', assignmentId);
    
    // Mettre à jour le statut de la commande correspondante
    final assignment = await _supabase
        .from('delivery_assignments')
        .select('order_id')
        .eq('id', assignmentId)
        .single();
    
    String orderStatus;
    switch (status) {
      case 'assigned':
      case 'going_to_pickup':
        orderStatus = 'assigned';
        break;
      case 'picked_up':
      case 'in_transit':
        orderStatus = 'in_transit';
        break;
      case 'delivered':
        orderStatus = 'delivered';
        break;
      default:
        orderStatus = status;
    }
    
    await _supabase.from('orders').update({
      'status': orderStatus,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', assignment['order_id']);
  }
  
  /// Vérifier si le livreur est arrivé (dans un rayon de 50m)
  bool isAtLocation(double currentLat, double currentLng, double targetLat, double targetLng) {
    final distance = Geolocator.distanceBetween(currentLat, currentLng, targetLat, targetLng);
    return distance <= 50; // 50 mètres
  }
  
  /// Calculer la distance entre deux points
  double calculateDistance(double lat1, double lng1, double lat2, double lng2) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2);
  }
  
  /// Estimer le temps d'arrivée (en minutes)
  int estimateArrivalTime(double distanceInMeters, {double avgSpeedKmh = 30}) {
    final distanceKm = distanceInMeters / 1000;
    final timeHours = distanceKm / avgSpeedKmh;
    return (timeHours * 60).ceil();
  }
  
  /// Prendre en charge une livraison (pour le livreur)
  Future<bool> assignDeliveryToSelf(String assignmentId, String deliveryPersonId) async {
    try {
      // Vérifier le nombre de livraisons en cours
      final currentDeliveries = await _supabase
          .from('delivery_assignments')
          .select('id')
          .eq('delivery_person_id', deliveryPersonId)
          .inFilter('status', ['assigned', 'going_to_pickup', 'at_pickup', 'picked_up', 'in_transit']);
      
      final currentCount = (currentDeliveries as List).length;
      
      final deliveryPerson = await _supabase
          .from('delivery_persons')
          .select('max_concurrent_deliveries')
          .eq('id', deliveryPersonId)
          .single();
      
      final maxDeliveries = deliveryPerson['max_concurrent_deliveries'] ?? 5;
      
      if (currentCount >= maxDeliveries) {
        throw Exception('Vous avez atteint la limite de $maxDeliveries livraisons simultanées');
      }
      
      await _supabase.from('delivery_assignments').update({
        'delivery_person_id': deliveryPersonId,
        'status': 'assigned',
        'assigned_at': DateTime.now().toIso8601String(),
      }).eq('id', assignmentId);
      
      return true;
    } catch (e) {
      debugPrint('Error assigning delivery: $e');
      rethrow;
    }
  }
  
  /// Obtenir les livraisons disponibles (pour le livreur)
  Future<List<Map<String, dynamic>>> getAvailableDeliveries() async {
    try {
      final response = await _supabase
          .from('delivery_assignments')
          .select('''
            *,
            order:orders(
              id,
              total_amount,
              customer:users!orders_customer_id_fkey(full_name, phone),
              shop:shops(name, address)
            )
          ''')
          .eq('status', 'pending')
          .isFilter('delivery_person_id', null)
          .order('created_at', ascending: true);
      
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting available deliveries: $e');
      return [];
    }
  }
  
  /// Obtenir les livraisons en cours du livreur
  Future<List<Map<String, dynamic>>> getMyActiveDeliveries(String deliveryPersonId) async {
    try {
      final response = await _supabase
          .from('delivery_assignments')
          .select('''
            *,
            order:orders(
              id,
              total_amount,
              payment_method,
              customer:users!orders_customer_id_fkey(full_name, phone),
              shop:shops(name, address, phone)
            )
          ''')
          .eq('delivery_person_id', deliveryPersonId)
          .inFilter('status', ['assigned', 'going_to_pickup', 'at_pickup', 'picked_up', 'in_transit', 'at_delivery'])
          .order('assigned_at', ascending: true);
      
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error getting my deliveries: $e');
      return [];
    }
  }
  
  void dispose() {
    _trackingSubscription?.cancel();
    _locationUpdateTimer?.cancel();
  }
}
