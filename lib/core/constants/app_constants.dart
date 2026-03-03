class AppConstants {
  // App Info
  static const String appName = 'AlDi';
  static const String appVersion = '1.0.0';
  
  // Supabase Configuration
  // TODO: Remplacer avec vos vraies clés Supabase
  static const String supabaseUrl = 'https://oetinkyyuvjorhkzczhr.supabase.co';
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9ldGlua3l5dXZqb3Joa3pjemhyIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njc2MjcxMTQsImV4cCI6MjA4MzIwMzExNH0.8948HrK8lcQ-gksZbw5SrHR-GbURmWVK10DkpT70HWc';
  
  // API Endpoints
  static const String baseUrl = 'YOUR_API_BASE_URL';
  
  // Payment Methods
  static const List<String> paymentMethods = [
    'Orange Money',
    'Moov Money',
    'Telecel Money',
    'Sank Money',
    'Wave',
  ];
  
  // User Types
  static const String userTypeCustomer = 'customer';
  static const String userTypeVendor = 'vendor';
  static const String userTypePremiumVendor = 'premium_vendor';
  
  // Delivery Types
  static const String deliveryTypeDirect = 'direct';
  static const String deliveryTypePickupPoint = 'pickup_point';
  
  // Order Status
  static const String orderStatusPending = 'pending';
  static const String orderStatusConfirmed = 'confirmed';
  static const String orderStatusProcessing = 'processing';
  static const String orderStatusShipped = 'shipped';
  static const String orderStatusDelivered = 'delivered';
  static const String orderStatusCancelled = 'cancelled';
  
  // Product Categories - Main Classes
  static const List<String> mainCategories = [
    'Vestimentaire',
    'Cuisine',
    'Électronique',
    'Maison & Jardin',
    'Sport & Loisirs',
    'Santé & Beauté',
    'Automobile',
    'Services',
  ];
  
  // Storage Keys
  static const String keyAuthToken = 'auth_token';
  static const String keyUserId = 'user_id';
  static const String keyUserType = 'user_type';
  static const String keyIsFirstLaunch = 'is_first_launch';
  
  // Pagination
  static const int defaultPageSize = 20;
  static const int productsPerPage = 20;
  
  // Image
  static const int maxImageSize = 5 * 1024 * 1024; // 5MB
  static const List<String> allowedImageFormats = ['jpg', 'jpeg', 'png'];
  
  // Video
  static const int maxVideoSize = 50 * 1024 * 1024; // 50MB
  static const int maxVideoLengthSeconds = 180; // 3 minutes for shorts
}
