import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ReviewService {
  static final ReviewService _instance = ReviewService._internal();
  factory ReviewService() => _instance;
  ReviewService._internal();

  final _supabase = Supabase.instance.client;

  /// Get reviews for a product
  Future<List<Map<String, dynamic>>> getProductReviews(String productId) async {
    try {
      final data = await _supabase
          .from('product_reviews')
          .select('*, users(full_name)')
          .eq('product_id', productId)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Error loading reviews: $e');
      return [];
    }
  }

  /// Get average rating for a product
  Future<Map<String, dynamic>> getProductRating(String productId) async {
    try {
      final reviews = await getProductReviews(productId);
      
      if (reviews.isEmpty) {
        return {
          'average': 0.0,
          'count': 0,
          'distribution': {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
        };
      }

      final ratings = reviews.map((r) => r['rating'] as int).toList();
      final average = ratings.reduce((a, b) => a + b) / ratings.length;
      
      final distribution = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
      for (var rating in ratings) {
        distribution[rating] = (distribution[rating] ?? 0) + 1;
      }

      return {
        'average': average,
        'count': ratings.length,
        'distribution': distribution,
      };
    } catch (e) {
      debugPrint('Error calculating rating: $e');
      return {
        'average': 0.0,
        'count': 0,
        'distribution': {5: 0, 4: 0, 3: 0, 2: 0, 1: 0},
      };
    }
  }

  /// Check if user has reviewed a product
  Future<Map<String, dynamic>?> getUserReview(
    String productId,
    String userId,
  ) async {
    try {
      final data = await _supabase
          .from('product_reviews')
          .select()
          .eq('product_id', productId)
          .eq('user_id', userId)
          .maybeSingle();

      return data;
    } catch (e) {
      debugPrint('Error checking user review: $e');
      return null;
    }
  }

  /// Add or update a review
  Future<bool> submitReview({
    required String productId,
    required String userId,
    required int rating,
    required String comment,
    String? reviewId,
  }) async {
    try {
      if (reviewId != null) {
        // Update existing review
        await _supabase.from('product_reviews').update({
          'rating': rating,
          'comment': comment,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', reviewId);
      } else {
        // Create new review
        await _supabase.from('product_reviews').insert({
          'product_id': productId,
          'user_id': userId,
          'rating': rating,
          'comment': comment,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      return true;
    } catch (e) {
      debugPrint('Error submitting review: $e');
      return false;
    }
  }

  /// Delete a review
  Future<bool> deleteReview(String reviewId) async {
    try {
      await _supabase.from('product_reviews').delete().eq('id', reviewId);
      return true;
    } catch (e) {
      debugPrint('Error deleting review: $e');
      return false;
    }
  }

  /// Check if user has purchased the product
  Future<bool> hasUserPurchasedProduct(
    String productId,
    String userId,
  ) async {
    try {
      final data = await _supabase
          .from('order_items')
          .select('id, orders!inner(customer_id, status)')
          .eq('product_id', productId)
          .eq('orders.customer_id', userId)
          .eq('orders.status', 'delivered');

      return data.isNotEmpty;
    } catch (e) {
      debugPrint('Error checking purchase: $e');
      return false;
    }
  }
}
