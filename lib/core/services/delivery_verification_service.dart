import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Service de vérification sécurisée des livraisons
/// - Validation GPS (livreur à moins de 100m)
/// - QR Code pour pickup
/// - Photo de preuve
class DeliveryVerificationService {
  static final _supabase = Supabase.instance.client;

  // ============================================================
  // MÉTHODE SIMPLIFIÉE - Utilise le numéro de commande (#XXXXXXXX)
  // ============================================================

  /// Génère les données QR simplifiées basées sur le numéro de commande
  /// Le QR contient juste le numéro de commande, pas besoin de code supplémentaire
  static Map<String, dynamic> generateSimpleQRData(String orderId) {
    final orderNumber = orderId.length >= 8
        ? orderId.substring(0, 8).toUpperCase()
        : orderId.toUpperCase();

    return {
      'success': true,
      'orderNumber': orderNumber,
      'qrData': json.encode({
        'type': 'ALDI_ORDER',
        'orderNumber': orderNumber,
        'orderId': orderId,
      }),
    };
  }

  /// Vérifie le numéro de commande et met à jour le statut approprié
  /// Cette méthode est utilisée pour:
  /// 1. Le LIVREUR qui récupère chez le vendeur (assigned → picked_up)
  /// 2. Le LIVREUR qui livre au client (picked_up → delivered)
  ///
  /// Le contexte est déterminé automatiquement par le statut actuel
  static Future<Map<String, dynamic>> verifyByOrderNumber({
    required String orderNumber,
    required String verifierId, // ID du livreur ou client
    String? assignmentId, // Pour le livreur
    String role = 'deliverer', // 'deliverer' ou 'client'
  }) async {
    try {
      // Nettoyer le numéro de commande
      String cleanOrderNumber = orderNumber.trim().toUpperCase();
      if (cleanOrderNumber.startsWith('#')) {
        cleanOrderNumber = cleanOrderNumber.substring(1);
      }

      // Trouver la commande par son numéro (premiers 8 caractères de l'UUID)
      // On doit chercher dans les commandes où l'ID commence par ce numéro
      final ordersResponse = await _supabase
          .from('orders')
          .select('id, status, customer_id, vendor_id, delivery_mode')
          .ilike('id', '$cleanOrderNumber%')
          .limit(1)
          .maybeSingle();

      if (ordersResponse == null) {
        return {
          'success': false,
          'error': 'Commande #$cleanOrderNumber non trouvée',
        };
      }

      final orderId = ordersResponse['id'] as String;
      final status = ordersResponse['status'] as String;
      final customerId = ordersResponse['customer_id'] as String?;
      final vendorId = ordersResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Déterminer l'action selon le statut actuel et le rôle
      if (role == 'deliverer') {
        // Le livreur vérifie
        if (assignmentId == null) {
          return {
            'success': false,
            'error': 'ID d\'assignation requis pour le livreur',
          };
        }

        // Vérifier que cette commande est bien assignée à ce livreur
        final assignment = await _supabase
            .from('delivery_assignments')
            .select('id, order_id, delivery_person_id, status')
            .eq('id', assignmentId)
            .maybeSingle();

        if (assignment == null || assignment['order_id'] != orderId) {
          return {
            'success': false,
            'error': 'Cette commande n\'est pas assignée à vous',
          };
        }

        final assignmentStatus = assignment['status'] as String;

        if (assignmentStatus == 'assigned') {
          // ÉTAPE 1: Livreur récupère chez le vendeur
          await _supabase
              .from('delivery_assignments')
              .update({
                'status': 'picked_up',
                'picked_up_at': now.toIso8601String(),
              })
              .eq('id', assignmentId);

          await _supabase
              .from('orders')
              .update({
                'status': 'in_transit',
                'picked_up_by_deliverer_at': now.toIso8601String(),
                'updated_at': now.toIso8601String(),
              })
              .eq('id', orderId);

          // Notifier le client
          if (customerId != null) {
            await _supabase.from('notifications').insert({
              'user_id': customerId,
              'title': '🚚 Colis récupéré !',
              'body':
                  'Votre livreur a récupéré votre colis. Il est en route vers vous !',
              'type': 'delivery_picked_up',
              'data': json.encode({'orderId': orderId}),
              'created_at': now.toIso8601String(),
            });
          }

          // Notifier le vendeur
          await _supabase.from('notifications').insert({
            'user_id': vendorId,
            'title': '📦 Colis remis au livreur',
            'body': 'Commande #$cleanOrderNumber récupérée par le livreur.',
            'type': 'package_handed_to_deliverer',
            'data': json.encode({'orderId': orderId}),
            'created_at': now.toIso8601String(),
          });

          return {
            'success': true,
            'action': 'picked_up',
            'orderId': orderId,
            'orderNumber': cleanOrderNumber,
            'message': '✅ Colis récupéré ! Direction le client 🚗',
          };
        } else if (assignmentStatus == 'picked_up') {
          // ÉTAPE 2: Livreur livre au client
          await _supabase
              .from('delivery_assignments')
              .update({
                'status': 'delivered',
                'delivered_at': now.toIso8601String(),
              })
              .eq('id', assignmentId);

          await _supabase
              .from('orders')
              .update({
                'status': 'delivered',
                'delivered_at': now.toIso8601String(),
                'updated_at': now.toIso8601String(),
              })
              .eq('id', orderId);

          // Notifier le client
          if (customerId != null) {
            await _supabase.from('notifications').insert({
              'user_id': customerId,
              'title': '📦 Commande livrée !',
              'body':
                  'Votre commande #$cleanOrderNumber a été livrée. Bon shopping !',
              'type': 'order_delivered',
              'data': json.encode({'orderId': orderId}),
              'created_at': now.toIso8601String(),
            });
          }

          return {
            'success': true,
            'action': 'delivered',
            'orderId': orderId,
            'orderNumber': cleanOrderNumber,
            'message': '🎉 Livraison terminée ! Bien joué !',
          };
        } else {
          return {
            'success': false,
            'error': 'Statut de livraison invalide: $assignmentStatus',
          };
        }
      } else if (role == 'client') {
        // Le client confirme la réception
        if (status != 'in_transit' && status != 'delivered') {
          return {
            'success': false,
            'error': 'La commande n\'est pas en cours de livraison',
          };
        }

        // Mettre à jour la commande
        await _supabase
            .from('orders')
            .update({
              'status': 'delivered',
              'delivered_at': now.toIso8601String(),
              'client_confirmed_at': now.toIso8601String(),
              'updated_at': now.toIso8601String(),
            })
            .eq('id', orderId);

        // IMPORTANT: Mettre aussi à jour le delivery_assignment pour que l'historique du livreur soit correct
        final assignment = await _supabase
            .from('delivery_assignments')
            .select('id, status, delivery_person_id')
            .eq('order_id', orderId)
            .inFilter('status', ['assigned', 'picked_up', 'arrived'])
            .maybeSingle();

        if (assignment != null) {
          await _supabase
              .from('delivery_assignments')
              .update({
                'status': 'delivered',
                'delivered_at': now.toIso8601String(),
              })
              .eq('id', assignment['id']);
        }

        // Notifier le livreur que le client a confirmé
        if (assignment != null) {
          final deliveryPersonId = assignment['delivery_person_id'];
          if (deliveryPersonId != null) {
            try {
              await _supabase.from('notifications').insert({
                'user_id': deliveryPersonId,
                'title': '✅ Commande remise au client !',
                'body':
                    'La commande #$cleanOrderNumber a été reçue par le client.',
                'type': 'delivery_confirmed',
                'data': json.encode({'orderId': orderId}),
                'created_at': now.toIso8601String(),
              });
            } catch (_) {
              // Ignorer les erreurs de notification
            }
          }
        }

        // Notifier le vendeur que la commande a été remise au client
        try {
          await _supabase.from('notifications').insert({
            'user_id': vendorId,
            'title': '📦 Commande remise au client !',
            'body':
                'La commande #$cleanOrderNumber a été livrée et confirmée par le client.',
            'type': 'delivery_completed',
            'data': json.encode({'orderId': orderId}),
            'created_at': now.toIso8601String(),
          });
        } catch (_) {
          // Ignorer les erreurs de notification
        }

        return {
          'success': true,
          'action': 'client_confirmed',
          'orderId': orderId,
          'orderNumber': cleanOrderNumber,
          'message': '✅ Réception confirmée !',
        };
      }

      return {'success': false, 'error': 'Rôle non reconnu'};
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Parse un QR code (format simplifié ou ancien format)
  /// Retourne le numéro de commande
  static String? parseQRCode(String qrData) {
    try {
      final data = json.decode(qrData);

      // Nouveau format simplifié
      if (data['type'] == 'ALDI_ORDER') {
        return data['orderNumber'] as String?;
      }

      // Anciens formats (rétrocompatibilité)
      if (data['orderId'] != null) {
        final orderId = data['orderId'] as String;
        return orderId.length >= 8
            ? orderId.substring(0, 8).toUpperCase()
            : orderId;
      }

      return null;
    } catch (e) {
      // Ce n'est pas du JSON, peut-être c'est directement le numéro de commande
      final cleaned = qrData.trim().toUpperCase();
      if (cleaned.startsWith('#')) {
        return cleaned.substring(1);
      }
      // Vérifier si ça ressemble à un numéro de commande (8 caractères hex)
      if (RegExp(r'^[A-F0-9]{8}$').hasMatch(cleaned)) {
        return cleaned;
      }
      return null;
    }
  }

  // ============================================================
  // ANCIENNES MÉTHODES (gardées pour rétrocompatibilité)
  // ============================================================

  /// Vérifie si le livreur est suffisamment proche du client pour marquer "arrivé"
  /// [deliveryLat], [deliveryLng] = position du client
  /// [maxDistanceMeters] = distance max autorisée (défaut: 100m)
  static Future<Map<String, dynamic>> verifyDeliveryProximity({
    required double deliveryLat,
    required double deliveryLng,
    int maxDistanceMeters = 100,
  }) async {
    try {
      // Vérifier les permissions de localisation
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return {
            'success': false,
            'error': 'Permission de localisation refusée',
            'canRetry': true,
          };
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return {
          'success': false,
          'error':
              'Permission de localisation refusée définitivement. Activez-la dans les paramètres.',
          'canRetry': false,
        };
      }

      // Obtenir la position actuelle du livreur
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );

      // Calculer la distance
      final distanceMeters = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        deliveryLat,
        deliveryLng,
      );

      final isClose = distanceMeters <= maxDistanceMeters;

      return {
        'success': isClose,
        'distance': distanceMeters.round(),
        'maxDistance': maxDistanceMeters,
        'currentLat': position.latitude,
        'currentLng': position.longitude,
        'error': isClose
            ? null
            : 'Vous êtes à ${distanceMeters.round()}m du client. Rapprochez-vous à moins de ${maxDistanceMeters}m.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de localisation: ${e.toString()}',
        'canRetry': true,
      };
    }
  }

  /// Génère un code QR unique pour le retrait en boutique
  /// Le QR contient un code sécurisé hashé
  static Future<Map<String, dynamic>> generatePickupQRCode({
    required String orderId,
    required String clientId,
  }) async {
    try {
      // Générer un code de vérification unique
      final verificationCode = _generateSecureCode(orderId, clientId);

      // Sauvegarder dans la base de données
      await _supabase
          .from('orders')
          .update({
            'pickup_verification_code': verificationCode,
            'pickup_code_generated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      return {
        'success': true,
        'code': verificationCode,
        'orderId': orderId,
        'qrData': json.encode({
          'type': 'YIIKA_PICKUP',
          'orderId': orderId,
          'code': verificationCode,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de génération du QR: ${e.toString()}',
      };
    }
  }

  /// Vérifie un QR code de retrait scanné par le vendeur
  static Future<Map<String, dynamic>> verifyPickupQRCode({
    required String qrData,
    required String vendorId,
  }) async {
    try {
      // Décoder le QR
      final data = json.decode(qrData);

      if (data['type'] != 'YIIKA_PICKUP') {
        return {
          'success': false,
          'error': 'QR code invalide. Ce n\'est pas un code de retrait YiiKA.',
        };
      }

      final orderId = data['orderId'] as String;
      final code = data['code'] as String;

      // Vérifier dans la base de données
      final orderResponse = await _supabase
          .from('orders')
          .select('id, status, pickup_verification_code, customer_id')
          .eq('id', orderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée'};
      }

      // Vérifier que le code correspond
      if (orderResponse['pickup_verification_code'] != code) {
        return {'success': false, 'error': 'Code de vérification invalide'};
      }

      // Vérifier le statut
      final status = orderResponse['status'] as String;
      if (status != 'ready_pickup') {
        return {
          'success': false,
          'error':
              'Cette commande n\'est pas prête pour le retrait (statut: $status)',
        };
      }

      final clientId = orderResponse['customer_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Mettre à jour le statut
      await _supabase
          .from('orders')
          .update({
            'status': 'delivered',
            'delivered_at': now.toIso8601String(),
            'pickup_verified_at': now.toIso8601String(),
            'pickup_verified_by': vendorId,
            'confirmation_deadline': now
                .add(const Duration(hours: 72))
                .toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // Envoyer une notification au client
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': '📦 Commande retirée !',
        'body':
            'Vous avez récupéré votre commande. Confirmez la réception pour finaliser.',
        'type': 'order_pickup_confirmed',
        'data': json.encode({'orderId': orderId, 'action': 'confirm_delivery'}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'clientId': clientId,
        'message': 'Retrait confirmé ! Le client a été notifié.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Génère un QR code unique pour le LIVREUR (livraisons)
  /// Le client scannera ce QR pour confirmer la réception
  static Future<Map<String, dynamic>> generateDeliveryQRCode({
    required String orderId,
    required String delivererId, // ID du livreur ou vendeur qui livre
  }) async {
    try {
      // Générer un code de vérification unique
      final verificationCode = _generateSecureCode(orderId, delivererId);

      // Sauvegarder dans la base de données
      await _supabase
          .from('orders')
          .update({
            'delivery_verification_code': verificationCode,
            'delivery_code_generated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      return {
        'success': true,
        'code': verificationCode,
        'orderId': orderId,
        'qrData': json.encode({
          'type': 'YIIKA_DELIVERY',
          'orderId': orderId,
          'code': verificationCode,
          'delivererId': delivererId,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de génération du QR: ${e.toString()}',
      };
    }
  }

  /// Vérifie un QR code de livraison scanné par le CLIENT
  /// Le client scanne le QR du livreur pour confirmer la réception
  static Future<Map<String, dynamic>> verifyDeliveryQRCodeByClient({
    required String qrData,
    required String clientId,
    required String orderId,
  }) async {
    try {
      // Décoder le QR
      final data = json.decode(qrData);

      if (data['type'] != 'YIIKA_DELIVERY') {
        return {
          'success': false,
          'error':
              'QR code invalide. Ce n\'est pas un code de livraison YiiKA.',
        };
      }

      final qrOrderId = data['orderId'] as String;
      final code = data['code'] as String;

      // Vérifier que c'est bien la commande du client
      if (qrOrderId != orderId) {
        return {
          'success': false,
          'error': 'Ce QR code ne correspond pas à votre commande.',
        };
      }

      // Vérifier dans la base de données
      final orderResponse = await _supabase
          .from('orders')
          .select(
            'id, status, delivery_verification_code, customer_id, vendor_id',
          )
          .eq('id', orderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée'};
      }

      // Vérifier que c'est bien la commande du client
      if (orderResponse['customer_id'] != clientId) {
        return {
          'success': false,
          'error': 'Cette commande ne vous appartient pas.',
        };
      }

      // Vérifier que le code correspond
      if (orderResponse['delivery_verification_code'] != code) {
        return {'success': false, 'error': 'Code de vérification invalide'};
      }

      // Vérifier le statut
      final status = orderResponse['status'] as String;
      if (status != 'shipped') {
        return {
          'success': false,
          'error':
              'Cette commande n\'est pas en cours de livraison (statut: $status)',
        };
      }

      final vendorId = orderResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Marquer comme reçu et compléter la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'completed',
            'delivered_at': now.toIso8601String(),
            'completed_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // Libérer l'escrow
      await _supabase
          .from('escrow_payments')
          .update({
            'status': 'released',
            'released_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('order_id', orderId)
          .eq('status', 'held');

      // Envoyer une notification au vendeur
      await _supabase.from('notifications').insert({
        'user_id': vendorId,
        'title': '💰 Paiement reçu !',
        'body':
            'Le client a confirmé la réception de sa commande. Le paiement a été libéré.',
        'type': 'payment_released',
        'data': json.encode({'orderId': orderId}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'message': 'Réception confirmée ! Le paiement a été libéré au vendeur.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Marque une commande comme "arrivée" après vérification GPS
  static Future<Map<String, dynamic>> markAsArrived({
    required String orderId,
    required double deliveryLat,
    required double deliveryLng,
    String? photoProofUrl,
  }) async {
    // D'abord vérifier la proximité
    final proximityCheck = await verifyDeliveryProximity(
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
    );

    if (!proximityCheck['success']) {
      return proximityCheck;
    }

    try {
      // Mettre à jour la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'delivered',
            'delivered_at': DateTime.now().toIso8601String(),
            'delivery_proof_photo': photoProofUrl,
            'delivery_verified_lat': proximityCheck['currentLat'],
            'delivery_verified_lng': proximityCheck['currentLng'],
            'delivery_distance_meters': proximityCheck['distance'],
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      return {
        'success': true,
        'message':
            'Livraison confirmée ! Distance: ${proximityCheck['distance']}m',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de mise à jour: ${e.toString()}',
      };
    }
  }

  /// Envoie un rappel au client pour confirmer la réception
  static Future<void> sendConfirmationReminder({
    required String orderId,
    required String clientId,
    required int hoursElapsed,
  }) async {
    try {
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': hoursElapsed >= 72
            ? '⏰ Dernière chance de confirmer'
            : '📦 Confirmez votre commande',
        'body': hoursElapsed >= 72
            ? 'Votre commande sera auto-confirmée dans quelques heures. Confirmez maintenant ou contestez si problème.'
            : 'Vous avez reçu votre commande ? Confirmez la réception pour finaliser.',
        'type': 'order_reminder',
        'data': json.encode({
          'orderId': orderId,
          'hoursElapsed': hoursElapsed,
          'action': 'confirm_delivery',
        }),
        'created_at': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Erreur envoi rappel: $e');
    }
  }

  /// Auto-confirme une commande après expiration du délai
  static Future<Map<String, dynamic>> autoConfirmExpiredOrder({
    required String orderId,
  }) async {
    try {
      // Récupérer la commande
      final order = await _supabase
          .from('orders')
          .select('id, status, delivered_at, customer_id')
          .eq('id', orderId)
          .single();

      if (order['status'] != 'delivered') {
        return {
          'success': false,
          'error': 'La commande n\'est pas en attente de confirmation',
        };
      }

      final deliveredAt = DateTime.parse(order['delivered_at']);
      final hoursSinceDelivery = DateTime.now().difference(deliveredAt).inHours;

      if (hoursSinceDelivery < 72) {
        return {
          'success': false,
          'error': 'Délai non expiré. ${72 - hoursSinceDelivery}h restantes.',
        };
      }

      // Auto-confirmer
      await _supabase.rpc(
        'release_escrow_payment',
        params: {'p_order_id': orderId},
      );

      // Notifier le client
      await _supabase.from('notifications').insert({
        'user_id': order['customer_id'],
        'title': '✅ Commande auto-confirmée',
        'body':
            'Votre commande a été automatiquement confirmée après 72h. Le paiement a été libéré au vendeur.',
        'type': 'order_auto_confirmed',
        'data': json.encode({'orderId': orderId}),
        'created_at': DateTime.now().toIso8601String(),
      });

      return {'success': true, 'message': 'Commande auto-confirmée après 72h'};
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur auto-confirmation: ${e.toString()}',
      };
    }
  }

  /// Vérifie un code de retrait manuel (fallback si QR ne fonctionne pas)
  /// Pour le VENDEUR qui vérifie le code du CLIENT
  static Future<Map<String, dynamic>> verifyPickupByManualCode({
    required String manualCode,
    required String vendorId,
  }) async {
    try {
      // Rechercher la commande par code de vérification
      final orderResponse = await _supabase
          .from('orders')
          .select('id, status, pickup_verification_code, customer_id')
          .eq('pickup_verification_code', manualCode)
          .maybeSingle();

      if (orderResponse == null) {
        return {
          'success': false,
          'error': 'Code invalide ou commande non trouvée',
        };
      }

      final orderId = orderResponse['id'] as String;

      // Vérifier le statut
      final status = orderResponse['status'] as String;
      if (status != 'ready_pickup') {
        return {
          'success': false,
          'error':
              'Cette commande n\'est pas prête pour le retrait (statut: $status)',
        };
      }

      final clientId = orderResponse['customer_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Mettre à jour le statut
      await _supabase
          .from('orders')
          .update({
            'status': 'delivered',
            'delivered_at': now.toIso8601String(),
            'pickup_verified_at': now.toIso8601String(),
            'pickup_verified_by': vendorId,
            'confirmation_deadline': now
                .add(const Duration(hours: 72))
                .toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // Envoyer une notification au client
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': '📦 Commande retirée !',
        'body':
            'Vous avez récupéré votre commande. Confirmez la réception pour finaliser.',
        'type': 'order_pickup_confirmed',
        'data': json.encode({'orderId': orderId, 'action': 'confirm_delivery'}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'clientId': clientId,
        'message': 'Retrait confirmé ! Le client a été notifié.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Vérifie un code de livraison manuel (fallback si QR ne fonctionne pas)
  /// Pour le CLIENT qui vérifie le code du LIVREUR
  static Future<Map<String, dynamic>> verifyDeliveryByManualCode({
    required String manualCode,
    required String clientId,
    required String orderId,
  }) async {
    try {
      // Vérifier dans la base de données
      final orderResponse = await _supabase
          .from('orders')
          .select(
            'id, status, delivery_verification_code, customer_id, vendor_id',
          )
          .eq('id', orderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée'};
      }

      // Vérifier que c'est bien la commande du client
      if (orderResponse['customer_id'] != clientId) {
        return {
          'success': false,
          'error': 'Cette commande ne vous appartient pas.',
        };
      }

      // Vérifier que le code correspond
      if (orderResponse['delivery_verification_code'] != manualCode) {
        return {'success': false, 'error': 'Code de vérification invalide'};
      }

      // Vérifier le statut
      final status = orderResponse['status'] as String;
      if (status != 'shipped') {
        return {
          'success': false,
          'error':
              'Cette commande n\'est pas en cours de livraison (statut: $status)',
        };
      }

      final vendorId = orderResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Marquer comme reçu et compléter la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'completed',
            'delivered_at': now.toIso8601String(),
            'completed_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // Libérer l'escrow
      await _supabase
          .from('escrow_payments')
          .update({
            'status': 'released',
            'released_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('order_id', orderId)
          .eq('status', 'held');

      // Envoyer une notification au vendeur
      await _supabase.from('notifications').insert({
        'user_id': vendorId,
        'title': '💰 Paiement reçu !',
        'body':
            'Le client a confirmé la réception de sa commande. Le paiement a été libéré.',
        'type': 'payment_released',
        'data': json.encode({'orderId': orderId}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'message': 'Réception confirmée ! Le paiement a été libéré au vendeur.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Génère un code sécurisé pour le pickup
  static String _generateSecureCode(String orderId, String identifier) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = Random.secure();
    final randomPart = List.generate(6, (_) => random.nextInt(10)).join();

    // Format: YIIKA-XXXXXX-TIMESTAMP
    return 'YK-$randomPart-${timestamp % 100000}';
  }

  // ============================================================
  // NOUVEAU: QR Code pour récupération par le LIVREUR chez le VENDEUR
  // ============================================================

  /// Génère un QR code pour le VENDEUR
  /// Le livreur scannera ce QR pour confirmer la récupération du colis
  static Future<Map<String, dynamic>> generateVendorPickupQRCode({
    required String orderId,
    required String vendorId,
  }) async {
    try {
      // Générer un code de vérification unique
      final verificationCode = _generateSecureCode(orderId, vendorId);

      // Sauvegarder dans la base de données (table delivery_assignments ou orders)
      await _supabase
          .from('orders')
          .update({
            'vendor_pickup_code': verificationCode,
            'vendor_pickup_code_generated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', orderId);

      return {
        'success': true,
        'code': verificationCode,
        'orderId': orderId,
        'qrData': json.encode({
          'type': 'YIIKA_VENDOR_PICKUP',
          'orderId': orderId,
          'code': verificationCode,
          'vendorId': vendorId,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        }),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de génération du QR: ${e.toString()}',
      };
    }
  }

  /// Vérifie un QR code de récupération scanné par le LIVREUR chez le VENDEUR
  /// Le livreur scanne le QR du vendeur pour confirmer qu'il a récupéré le colis
  static Future<Map<String, dynamic>> verifyVendorPickupByDeliverer({
    required String qrData,
    required String delivererId,
    required String assignmentId,
  }) async {
    try {
      // Décoder le QR
      Map<String, dynamic> data;
      try {
        data = json.decode(qrData);
      } catch (e) {
        return {
          'success': false,
          'error': 'QR code invalide. Format non reconnu.',
        };
      }

      if (data['type'] != 'YIIKA_VENDOR_PICKUP') {
        return {
          'success': false,
          'error':
              'QR code invalide. Ce n\'est pas un code de récupération vendeur.',
        };
      }

      final orderId = data['orderId'] as String;
      final code = data['code'] as String;

      // Vérifier dans la base de données
      final orderResponse = await _supabase
          .from('orders')
          .select('id, status, vendor_pickup_code, customer_id, vendor_id')
          .eq('id', orderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée'};
      }

      // Vérifier que le code correspond
      if (orderResponse['vendor_pickup_code'] != code) {
        return {
          'success': false,
          'error': 'Code de vérification invalide ou expiré',
        };
      }

      // Vérifier que la commande est bien assignée à ce livreur
      final assignmentResponse = await _supabase
          .from('delivery_assignments')
          .select('id, order_id, delivery_person_id, status')
          .eq('id', assignmentId)
          .maybeSingle();

      if (assignmentResponse == null) {
        return {'success': false, 'error': 'Assignment non trouvé'};
      }

      if (assignmentResponse['order_id'] != orderId) {
        return {
          'success': false,
          'error': 'Ce QR code ne correspond pas à votre livraison assignée.',
        };
      }

      final clientId = orderResponse['customer_id'] as String;
      final vendorId = orderResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Mettre à jour le statut
      // 1. Mettre à jour delivery_assignment
      await _supabase
          .from('delivery_assignments')
          .update({
            'status': 'picked_up',
            'picked_up_at': now.toIso8601String(),
          })
          .eq('id', assignmentId);

      // 2. Mettre à jour la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'in_transit',
            'picked_up_by_deliverer_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // 3. Notifier le CLIENT que le colis a été récupéré
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': '🚚 Colis récupéré !',
        'body':
            'Votre livreur a récupéré votre colis chez le vendeur. Il est en route vers vous !',
        'type': 'delivery_picked_up',
        'data': json.encode({'orderId': orderId, 'assignmentId': assignmentId}),
        'created_at': now.toIso8601String(),
      });

      // 4. Notifier le VENDEUR que le colis a été remis au livreur
      await _supabase.from('notifications').insert({
        'user_id': vendorId,
        'title': '📦 Colis remis au livreur',
        'body':
            'Le livreur a confirmé la récupération du colis. La livraison est en cours.',
        'type': 'package_handed_to_deliverer',
        'data': json.encode({'orderId': orderId, 'assignmentId': assignmentId}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'message':
            'Colis récupéré ! Le client a été notifié. Direction la livraison !',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Vérifie un code manuel de récupération (fallback si QR ne fonctionne pas)
  /// Pour le LIVREUR qui vérifie le code du VENDEUR
  static Future<Map<String, dynamic>> verifyVendorPickupByManualCode({
    required String manualCode,
    required String delivererId,
    required String assignmentId,
  }) async {
    // Rediriger vers la nouvelle méthode qui utilise le numéro de commande
    return verifyVendorPickupByOrderNumber(
      orderNumber: manualCode,
      delivererId: delivererId,
      assignmentId: assignmentId,
    );
  }

  /// Vérifie par numéro de commande (#XXXXXXXX) - la méthode simplifiée
  /// Pour le LIVREUR qui entre le numéro de commande affiché chez le vendeur
  static Future<Map<String, dynamic>> verifyVendorPickupByOrderNumber({
    required String orderNumber,
    required String delivererId,
    required String assignmentId,
  }) async {
    try {
      // Nettoyer le numéro de commande
      String cleanOrderNumber = orderNumber.trim().toUpperCase();
      if (cleanOrderNumber.startsWith('#')) {
        cleanOrderNumber = cleanOrderNumber.substring(1);
      }

      // D'abord récupérer l'assignment pour trouver l'order_id
      final assignmentResponse = await _supabase
          .from('delivery_assignments')
          .select('id, order_id, delivery_person_id, status')
          .eq('id', assignmentId)
          .maybeSingle();

      if (assignmentResponse == null) {
        return {'success': false, 'error': 'Livraison non trouvée.'};
      }

      final assignedOrderId = assignmentResponse['order_id'] as String;

      // Vérifier que le numéro de commande correspond (les 8 premiers caractères de l'UUID)
      final expectedOrderNumber = assignedOrderId.substring(0, 8).toUpperCase();

      if (cleanOrderNumber != expectedOrderNumber) {
        return {
          'success': false,
          'error':
              'Le numéro de commande ne correspond pas. Attendu: #$expectedOrderNumber',
        };
      }

      // Récupérer les détails de la commande
      final orderResponse = await _supabase
          .from('orders')
          .select('id, status, customer_id, vendor_id')
          .eq('id', assignedOrderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée.'};
      }

      final orderId = orderResponse['id'] as String;
      final clientId = orderResponse['customer_id'] as String;
      final vendorId = orderResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Mettre à jour le statut
      await _supabase
          .from('delivery_assignments')
          .update({
            'status': 'picked_up',
            'picked_up_at': now.toIso8601String(),
          })
          .eq('id', assignmentId);

      await _supabase
          .from('orders')
          .update({
            'status': 'in_transit',
            'picked_up_by_deliverer_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // Notifier le CLIENT
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': '🚚 Colis récupéré !',
        'body':
            'Votre livreur a récupéré votre colis chez le vendeur. Il est en route vers vous !',
        'type': 'delivery_picked_up',
        'data': json.encode({'orderId': orderId, 'assignmentId': assignmentId}),
        'created_at': now.toIso8601String(),
      });

      // Notifier le VENDEUR
      await _supabase.from('notifications').insert({
        'user_id': vendorId,
        'title': '📦 Colis remis au livreur',
        'body': 'Le livreur a confirmé la récupération du colis.',
        'type': 'package_handed_to_deliverer',
        'data': json.encode({'orderId': orderId}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'message': 'Colis récupéré ! Le client a été notifié.',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  // ============================================================
  // QR CODE DE LA COMMANDE - Scanné par le LIVREUR
  // Le livreur scanne le QR imprimé sur le colis/bon de commande
  // ============================================================

  /// Vérifie le QR code de la COMMANDE scanné par le LIVREUR chez le vendeur
  /// Le livreur scanne le QR code qui est sur le colis pour confirmer la récupération
  static Future<Map<String, dynamic>> verifyOrderQRCodeByDeliverer({
    required String qrData,
    required String delivererId,
    required String assignmentId,
  }) async {
    try {
      // Décoder le QR
      Map<String, dynamic> data;
      try {
        data = json.decode(qrData);
      } catch (e) {
        return {
          'success': false,
          'error': 'QR code invalide. Format non reconnu.',
        };
      }

      // Accepter les deux types: YIIKA_PICKUP (QR de commande) ou YIIKA_VENDOR_PICKUP (legacy)
      if (data['type'] != 'YIIKA_PICKUP' &&
          data['type'] != 'YIIKA_VENDOR_PICKUP') {
        return {
          'success': false,
          'error':
              'QR code invalide. Ce n\'est pas un QR code de commande YiiKA.',
        };
      }

      final orderId = data['orderId'] as String;
      final code = data['code'] as String;

      // Vérifier dans la base de données
      final orderResponse = await _supabase
          .from('orders')
          .select(
            'id, status, pickup_verification_code, vendor_pickup_code, customer_id, vendor_id',
          )
          .eq('id', orderId)
          .maybeSingle();

      if (orderResponse == null) {
        return {'success': false, 'error': 'Commande non trouvée'};
      }

      // Vérifier que le code correspond (soit pickup_verification_code, soit vendor_pickup_code)
      final pickupCode = orderResponse['pickup_verification_code'] as String?;
      final vendorPickupCode = orderResponse['vendor_pickup_code'] as String?;

      if (code != pickupCode && code != vendorPickupCode) {
        return {
          'success': false,
          'error': 'Code de vérification invalide ou expiré',
        };
      }

      // Vérifier que la commande est bien assignée à ce livreur
      final assignmentResponse = await _supabase
          .from('delivery_assignments')
          .select('id, order_id, delivery_person_id, status')
          .eq('id', assignmentId)
          .maybeSingle();

      if (assignmentResponse == null) {
        return {'success': false, 'error': 'Assignment non trouvé'};
      }

      if (assignmentResponse['order_id'] != orderId) {
        return {
          'success': false,
          'error': 'Ce QR code ne correspond pas à votre livraison assignée.',
        };
      }

      final clientId = orderResponse['customer_id'] as String;
      final vendorId = orderResponse['vendor_id'] as String;
      final now = DateTime.now();

      // Tout est bon ! Mettre à jour le statut
      // 1. Mettre à jour delivery_assignment
      await _supabase
          .from('delivery_assignments')
          .update({
            'status': 'picked_up',
            'picked_up_at': now.toIso8601String(),
          })
          .eq('id', assignmentId);

      // 2. Mettre à jour la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'in_transit',
            'picked_up_by_deliverer_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', orderId);

      // 3. Notifier le CLIENT que le colis a été récupéré
      await _supabase.from('notifications').insert({
        'user_id': clientId,
        'title': '🚚 Colis récupéré !',
        'body':
            'Votre livreur a récupéré votre colis chez le vendeur. Il est en route vers vous !',
        'type': 'delivery_picked_up',
        'data': json.encode({'orderId': orderId, 'assignmentId': assignmentId}),
        'created_at': now.toIso8601String(),
      });

      // 4. Notifier le VENDEUR que le colis a été remis au livreur
      await _supabase.from('notifications').insert({
        'user_id': vendorId,
        'title': '📦 Colis remis au livreur',
        'body':
            'Le livreur a confirmé la récupération du colis. La livraison est en cours.',
        'type': 'package_handed_to_deliverer',
        'data': json.encode({'orderId': orderId, 'assignmentId': assignmentId}),
        'created_at': now.toIso8601String(),
      });

      return {
        'success': true,
        'orderId': orderId,
        'message':
            'Colis récupéré ! Le client a été notifié. Direction la livraison !',
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Erreur de vérification: ${e.toString()}',
      };
    }
  }

  /// Vérifie un code manuel de commande (fallback si QR ne fonctionne pas)
  /// Pour le LIVREUR qui entre le numéro de commande (#XXXXXXXX)
  static Future<Map<String, dynamic>> verifyOrderCodeByDelivererManually({
    required String manualCode,
    required String delivererId,
    required String assignmentId,
  }) async {
    // Utiliser la nouvelle méthode simplifiée basée sur le numéro de commande
    return verifyVendorPickupByOrderNumber(
      orderNumber: manualCode,
      delivererId: delivererId,
      assignmentId: assignmentId,
    );
  }
}

/// Widget pour afficher le QR code de retrait
class PickupQRCodeWidget extends StatelessWidget {
  final String qrData;
  final String orderId;
  final String verificationCode;

  const PickupQRCodeWidget({
    super.key,
    required this.qrData,
    required this.orderId,
    required this.verificationCode,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.qr_code_2, size: 40, color: Colors.green),
          const SizedBox(height: 12),
          const Text(
            'Code de retrait',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Montrez ce QR code au vendeur',
            style: TextStyle(color: Colors.grey[600]),
          ),
          const SizedBox(height: 20),

          // QR Code
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.green, width: 3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(
              data: qrData,
              version: QrVersions.auto,
              size: 200,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Colors.green,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black87,
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Code manuel de secours
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.vpn_key, size: 20, color: Colors.grey),
                const SizedBox(width: 8),
                Text(
                  verificationCode,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Text(
            'Code de secours si le scan échoue',
            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }
}
