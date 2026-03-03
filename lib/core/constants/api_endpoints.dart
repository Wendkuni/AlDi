class ApiEndpoints {
  // Auth
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String logout = '/auth/logout';
  static const String refreshToken = '/auth/refresh';
  
  // User
  static const String userProfile = '/user/profile';
  static const String updateProfile = '/user/update';
  static const String uploadAvatar = '/user/avatar';
  
  // Products
  static const String products = '/products';
  static const String productDetail = '/products/:id';
  static const String createProduct = '/products/create';
  static const String updateProduct = '/products/:id/update';
  static const String deleteProduct = '/products/:id/delete';
  static const String searchProducts = '/products/search';
  static const String scanProduct = '/products/scan';
  
  // Categories
  static const String categories = '/categories';
  static const String subcategories = '/categories/:id/subcategories';
  
  // Orders
  static const String orders = '/orders';
  static const String orderDetail = '/orders/:id';
  static const String createOrder = '/orders/create';
  static const String updateOrderStatus = '/orders/:id/status';
  static const String myOrders = '/orders/my-orders';
  static const String vendorOrders = '/orders/vendor-orders';
  
  // Payments
  static const String initiatePayment = '/payments/initiate';
  static const String verifyPayment = '/payments/verify';
  static const String paymentHistory = '/payments/history';
  
  // Delivery
  static const String deliveryPoints = '/delivery/points';
  static const String trackDelivery = '/delivery/track/:id';
  static const String assignDelivery = '/delivery/assign';
  
  // Vendor
  static const String vendorShop = '/vendor/shop';
  static const String upgradeToVendor = '/vendor/upgrade';
  static const String upgradeToPremium = '/vendor/upgrade-premium';
  
  // Marketing
  static const String liveStreams = '/marketing/live-streams';
  static const String startLiveStream = '/marketing/live/start';
  static const String endLiveStream = '/marketing/live/end';
  static const String shorts = '/marketing/shorts';
  static const String uploadShort = '/marketing/shorts/upload';
  
  // Search
  static const String searchGeneral = '/search';
  static const String searchSuggestions = '/search/suggestions';
}
