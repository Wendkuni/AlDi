import 'package:go_router/go_router.dart';

// Auth screens
import 'package:yiika_app/features/auth/presentation/pages/splash_screen.dart';
import 'package:yiika_app/features/auth/presentation/pages/onboarding_page.dart';
import 'package:yiika_app/features/auth/presentation/pages/login_page.dart';
import 'package:yiika_app/features/auth/presentation/pages/register_page.dart';

// Client screens
import 'package:yiika_app/features/client/presentation/pages/client_main_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/products_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/product_detail_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/categories_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/cart_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/checkout_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/order_detail_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/search_screen.dart';

// Admin screens
import 'package:yiika_app/features/admin/presentation/pages/admin_login_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/admin_dashboard_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/admin_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/admin_activity_logs_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/users_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/products_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/orders_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/payments_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/statistics_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/ads_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/vendor_delivery_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/vendors_management_page.dart';
import 'package:yiika_app/features/admin/presentation/pages/delivery_management_page.dart';

// Vendor screens
import 'package:yiika_app/features/vendor/presentation/pages/vendor_register_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_main_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_products_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_orders_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_profile_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_live_dashboard_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_start_live_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_flash_sales_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_shops_screen.dart';
import 'package:yiika_app/features/vendor/presentation/pages/vendor_group_purchases_screen.dart';

// Client shop screen
import 'package:yiika_app/features/client/presentation/pages/shop_detail_screen.dart';

// Shared screens
import 'package:yiika_app/features/shared/presentation/pages/notifications_screen.dart';
import 'package:yiika_app/features/shared/presentation/pages/chat_screen.dart';
import 'package:yiika_app/features/shared/presentation/pages/product_reviews_screen.dart';
import 'package:yiika_app/features/shared/presentation/pages/delivery_tracking_screen.dart';
import 'package:yiika_app/features/shared/presentation/pages/in_app_navigation_screen.dart';

// Client Live screens
import 'package:yiika_app/features/client/presentation/pages/live_streams_screen.dart';
import 'package:yiika_app/features/client/presentation/pages/live_viewer_screen.dart';

// Gamification screens
import 'package:yiika_app/features/gamification/presentation/pages/flash_sales_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/group_purchases_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/group_purchase_payment_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/daily_checkin_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/referral_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/spin_wheel_page.dart';
import 'package:yiika_app/features/gamification/presentation/pages/points_shop_page.dart';

// Delivery screens
import 'package:yiika_app/features/delivery/presentation/pages/delivery_setup_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_pending_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_dashboard_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_profile_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_history_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_earnings_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/delivery_main_screen.dart';
import 'package:yiika_app/features/delivery/presentation/pages/live_tracking_screen.dart';

class AppRouter {
  static final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: [
      // ============ AUTH ROUTES ============
      GoRoute(
        path: '/',
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterPage(),
      ),

      // ============ CLIENT ROUTES ============
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const ClientMainScreen(initialIndex: 0),
      ),
      GoRoute(
        path: '/products',
        name: 'products',
        builder: (context, state) {
          final categoryId = state.uri.queryParameters['category'];
          final subcategoryId = state.uri.queryParameters['subcategory'];
          final filter =
              state.uri.queryParameters['filter']; // 'featured' ou 'new'
          return ProductsScreen(
            categoryId: categoryId,
            subcategoryId: subcategoryId,
            filter: filter,
          );
        },
      ),
      GoRoute(
        path: '/categories',
        name: 'categories',
        builder: (context, state) => const CategoriesScreen(),
      ),
      GoRoute(
        path: '/product/:id',
        name: 'product-detail',
        builder: (context, state) {
          final productId = state.pathParameters['id']!;
          return ProductDetailScreen(productId: productId);
        },
      ),
      GoRoute(
        path: '/cart',
        name: 'cart',
        builder: (context, state) => const CartScreen(),
      ),
      GoRoute(
        path: '/checkout',
        name: 'checkout',
        builder: (context, state) => const CheckoutScreen(),
      ),
      GoRoute(
        path: '/orders',
        name: 'orders',
        builder: (context, state) => const ClientMainScreen(initialIndex: 2),
      ),
      GoRoute(
        path: '/order/:id',
        name: 'order-detail',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return OrderDetailScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/order/:id/tracking',
        name: 'order-tracking',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          final role = state.uri.queryParameters['role'] ?? 'customer';
          return DeliveryTrackingScreen(orderId: orderId, viewerRole: role);
        },
      ),
      GoRoute(
        path: '/navigation',
        name: 'in-app-navigation',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return InAppNavigationScreen(
            destinationLat: extra['lat'] as double,
            destinationLng: extra['lng'] as double,
            destinationName: extra['name'] as String,
            destinationAddress: extra['address'] as String?,
            orderId: extra['orderId'] as String?,
            shopName: extra['shopName'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ClientMainScreen(initialIndex: 4),
      ),
      GoRoute(
        path: '/search',
        name: 'search',
        builder: (context, state) => const SearchScreen(),
      ),

      // ============ VENDOR ROUTES ============
      GoRoute(
        path: '/vendor',
        name: 'vendor',
        builder: (context, state) => const VendorMainScreen(),
      ),
      GoRoute(
        path: '/vendor/register',
        name: 'vendor-register',
        builder: (context, state) => const VendorRegisterScreen(),
      ),
      GoRoute(
        path: '/vendor/dashboard',
        name: 'vendor-dashboard',
        builder: (context, state) => const VendorMainScreen(),
      ),
      GoRoute(
        path: '/vendor/products',
        name: 'vendor-products',
        builder: (context, state) => const VendorProductsScreen(),
      ),
      GoRoute(
        path: '/vendor/orders',
        name: 'vendor-orders',
        builder: (context, state) => const VendorOrdersScreen(),
      ),
      GoRoute(
        path: '/vendor/profile',
        name: 'vendor-profile',
        builder: (context, state) => const VendorProfileScreen(),
      ),
      GoRoute(
        path: '/vendor/flash-sales',
        name: 'vendor-flash-sales',
        builder: (context, state) => const VendorFlashSalesScreen(),
      ),
      GoRoute(
        path: '/vendor/shops',
        name: 'vendor-shops',
        builder: (context, state) => const VendorShopsScreen(),
      ),
      GoRoute(
        path: '/vendor/group-purchases',
        name: 'vendor-group-purchases',
        builder: (context, state) => const VendorGroupPurchasesScreen(),
      ),
      GoRoute(
        path: '/shop/:shopId',
        name: 'shop-detail',
        builder: (context, state) {
          final shopId = state.pathParameters['shopId']!;
          return ShopDetailScreen(shopId: shopId);
        },
      ),

      // ============ SHARED ROUTES ============
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/conversations',
        name: 'conversations',
        builder: (context, state) => const ClientMainScreen(initialIndex: 3),
      ),
      GoRoute(
        path: '/chat/:conversationId',
        name: 'chat',
        builder: (context, state) {
          final conversationId = state.pathParameters['conversationId']!;
          final extra = state.extra as Map<String, dynamic>?;
          return ChatScreen(
            conversationId: conversationId,
            otherUserName: extra?['otherUserName'] ?? 'Utilisateur',
            otherUserId: extra?['otherUserId'] ?? '',
          );
        },
      ),
      GoRoute(
        path: '/product/:productId/reviews',
        name: 'product-reviews',
        builder: (context, state) {
          final productId = state.pathParameters['productId']!;
          final extra = state.extra as Map<String, dynamic>?;
          return ProductReviewsScreen(
            productId: productId,
            productName: extra?['productName'] ?? 'Produit',
          );
        },
      ),

      // ============ ADMIN ROUTES ============
      GoRoute(
        path: '/admin/login',
        name: 'admin-login',
        builder: (context, state) => const AdminLoginPage(),
      ),
      GoRoute(
        path: '/admin/dashboard',
        name: 'admin-dashboard',
        builder: (context, state) => const AdminDashboardPage(),
      ),
      GoRoute(
        path: '/admin/users',
        name: 'admin-users',
        builder: (context, state) => const UsersManagementPage(),
      ),
      GoRoute(
        path: '/admin/products',
        name: 'admin-products',
        builder: (context, state) => const ProductsManagementPage(),
      ),
      GoRoute(
        path: '/admin/orders',
        name: 'admin-orders',
        builder: (context, state) => const OrdersManagementPage(),
      ),
      GoRoute(
        path: '/admin/payments',
        name: 'admin-payments',
        builder: (context, state) => const PaymentsManagementPage(),
      ),
      GoRoute(
        path: '/admin/admins',
        name: 'admin-management',
        builder: (context, state) => const AdminManagementPage(),
      ),
      GoRoute(
        path: '/admin/logs',
        name: 'admin-logs',
        builder: (context, state) => const AdminActivityLogsPage(),
      ),
      GoRoute(
        path: '/admin/statistics',
        name: 'admin-statistics',
        builder: (context, state) => const StatisticsPage(),
      ),
      GoRoute(
        path: '/admin/ads',
        name: 'admin-ads',
        builder: (context, state) => const AdsManagementPage(),
      ),
      GoRoute(
        path: '/admin/vendors-delivery',
        name: 'admin-vendors-delivery',
        builder: (context, state) => const VendorDeliveryManagementPage(),
      ),
      GoRoute(
        path: '/admin/vendors',
        name: 'admin-vendors',
        builder: (context, state) => const VendorsManagementPage(),
      ),
      GoRoute(
        path: '/admin/delivery',
        name: 'admin-delivery',
        builder: (context, state) => const DeliveryManagementPage(),
      ),

      // ============ LIVE STREAMING ROUTES ============
      // Client routes
      GoRoute(
        path: '/lives',
        name: 'live-streams',
        builder: (context, state) => const LiveStreamsScreen(),
      ),
      GoRoute(
        path: '/live/:streamId',
        name: 'live-viewer',
        builder: (context, state) {
          final streamId = state.pathParameters['streamId']!;
          return LiveViewerScreen(streamId: streamId);
        },
      ),
      // Vendor routes
      GoRoute(
        path: '/vendor/live',
        name: 'vendor-live-dashboard',
        builder: (context, state) => const VendorLiveDashboardScreen(),
      ),
      GoRoute(
        path: '/vendor/live/start',
        name: 'vendor-start-live',
        builder: (context, state) => const VendorStartLiveScreen(),
      ),
      GoRoute(
        path: '/vendor/live/start/:streamId',
        name: 'vendor-start-live-existing',
        builder: (context, state) {
          final streamId = state.pathParameters['streamId'];
          return VendorStartLiveScreen(streamId: streamId);
        },
      ),

      // ============ GAMIFICATION ROUTES ============
      GoRoute(
        path: '/flash-sales',
        name: 'flash-sales',
        builder: (context, state) => const FlashSalesPage(),
      ),
      GoRoute(
        path: '/group-purchases',
        name: 'group-purchases',
        builder: (context, state) => const GroupPurchasesPage(),
      ),
      GoRoute(
        path: '/group-purchase-payment/:id',
        name: 'group-purchase-payment',
        builder: (context, state) {
          final groupId = state.pathParameters['id']!;
          return GroupPurchasePaymentPage(groupPurchaseId: groupId);
        },
      ),
      GoRoute(
        path: '/checkin',
        name: 'daily-checkin',
        builder: (context, state) => const DailyCheckinPage(),
      ),
      GoRoute(
        path: '/referral',
        name: 'referral',
        builder: (context, state) => const ReferralPage(),
      ),
      GoRoute(
        path: '/spin-wheel',
        name: 'spin-wheel',
        builder: (context, state) => const SpinWheelPage(),
      ),
      GoRoute(
        path: '/points-shop',
        name: 'points-shop',
        builder: (context, state) => const PointsShopPage(),
      ),

      // ============ DELIVERY ROUTES ============
      GoRoute(
        path: '/delivery/setup',
        name: 'delivery-setup',
        builder: (context, state) => const DeliverySetupScreen(),
      ),
      GoRoute(
        path: '/delivery/pending',
        name: 'delivery-pending',
        builder: (context, state) => const DeliveryPendingScreen(),
      ),
      GoRoute(
        path: '/delivery/dashboard',
        name: 'delivery-dashboard',
        builder: (context, state) => const DeliveryMainScreen(initialIndex: 0),
      ),
      GoRoute(
        path: '/delivery/profile',
        name: 'delivery-profile',
        builder: (context, state) => const DeliveryMainScreen(initialIndex: 4),
      ),
      GoRoute(
        path: '/delivery/history',
        name: 'delivery-history',
        builder: (context, state) => const DeliveryMainScreen(initialIndex: 1),
      ),
      GoRoute(
        path: '/delivery/earnings',
        name: 'delivery-earnings',
        builder: (context, state) => const DeliveryMainScreen(initialIndex: 2),
      ),
      GoRoute(
        path: '/delivery/messages',
        name: 'delivery-messages',
        builder: (context, state) => const DeliveryMainScreen(initialIndex: 3),
      ),
      GoRoute(
        path: '/tracking/:orderId',
        name: 'live-tracking',
        builder: (context, state) {
          final orderId = state.pathParameters['orderId']!;
          return LiveTrackingScreen(orderId: orderId);
        },
      ),
    ],
  );
}
