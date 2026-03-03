/// Classe contenant toutes les traductions de l'application
/// Utilisation: AppTranslations.of(context).homeTitle
class AppTranslations {
  final String languageCode;
  
  AppTranslations(this.languageCode);
  
  static AppTranslations of(String langCode) => AppTranslations(langCode);
  
  // ============================================
  // NAVIGATION & GÉNÉRAL
  // ============================================
  String get home => _t('home', 'Accueil', 'Home', '首页');
  String get search => _t('search', 'Rechercher', 'Search', '搜索');
  String get cart => _t('cart', 'Panier', 'Cart', '购物车');
  String get profile => _t('profile', 'Profil', 'Profile', '个人资料');
  String get settings => _t('settings', 'Paramètres', 'Settings', '设置');
  String get notifications => _t('notifications', 'Notifications', 'Notifications', '通知');
  String get messages => _t('messages', 'Messages', 'Messages', '消息');
  String get help => _t('help', 'Aide', 'Help', '帮助');
  String get about => _t('about', 'À propos', 'About', '关于');
  String get logout => _t('logout', 'Déconnexion', 'Logout', '退出登录');
  String get login => _t('login', 'Connexion', 'Login', '登录');
  String get register => _t('register', 'Inscription', 'Register', '注册');
  String get cancel => _t('cancel', 'Annuler', 'Cancel', '取消');
  String get confirm => _t('confirm', 'Confirmer', 'Confirm', '确认');
  String get save => _t('save', 'Enregistrer', 'Save', '保存');
  String get delete => _t('delete', 'Supprimer', 'Delete', '删除');
  String get edit => _t('edit', 'Modifier', 'Edit', '编辑');
  String get close => _t('close', 'Fermer', 'Close', '关闭');
  String get back => _t('back', 'Retour', 'Back', '返回');
  String get next => _t('next', 'Suivant', 'Next', '下一步');
  String get previous => _t('previous', 'Précédent', 'Previous', '上一步');
  String get loading => _t('loading', 'Chargement...', 'Loading...', '加载中...');
  String get retry => _t('retry', 'Réessayer', 'Retry', '重试');
  String get ok => _t('ok', 'OK', 'OK', '好的');
  String get yes => _t('yes', 'Oui', 'Yes', '是');
  String get no => _t('no', 'Non', 'No', '否');
  
  // ============================================
  // AUTHENTIFICATION
  // ============================================
  String get welcomeBack => _t('welcomeBack', 'Bon retour!', 'Welcome back!', '欢迎回来！');
  String get createAccount => _t('createAccount', 'Créer un compte', 'Create account', '创建账户');
  String get phoneNumber => _t('phoneNumber', 'Numéro de téléphone', 'Phone number', '电话号码');
  String get password => _t('password', 'Mot de passe', 'Password', '密码');
  String get confirmPassword => _t('confirmPassword', 'Confirmer le mot de passe', 'Confirm password', '确认密码');
  String get fullName => _t('fullName', 'Nom complet', 'Full name', '全名');
  String get email => _t('email', 'Email', 'Email', '邮箱');
  String get forgotPassword => _t('forgotPassword', 'Mot de passe oublié?', 'Forgot password?', '忘记密码？');
  String get resetPassword => _t('resetPassword', 'Réinitialiser le mot de passe', 'Reset password', '重置密码');
  String get alreadyHaveAccount => _t('alreadyHaveAccount', 'Déjà un compte?', 'Already have an account?', '已有账户？');
  String get dontHaveAccount => _t('dontHaveAccount', 'Pas encore de compte?', "Don't have an account?", '还没有账户？');
  String get loginSuccess => _t('loginSuccess', 'Connexion réussie', 'Login successful', '登录成功');
  String get registerSuccess => _t('registerSuccess', 'Inscription réussie', 'Registration successful', '注册成功');
  String get invalidCredentials => _t('invalidCredentials', 'Identifiants incorrects', 'Invalid credentials', '凭证无效');
  String get accountType => _t('accountType', 'Type de compte', 'Account type', '账户类型');
  String get customer => _t('customer', 'Client', 'Customer', '客户');
  String get vendor => _t('vendor', 'Vendeur', 'Vendor', '卖家');
  String get deliveryPerson => _t('deliveryPerson', 'Livreur', 'Delivery person', '配送员');
  String get loginWithPhone => _t('loginWithPhone', 'Connectez-vous avec votre numéro', 'Login with your phone number', '使用手机号登录');
  String get enterPhoneNumber => _t('enterPhoneNumber', 'Veuillez entrer votre numéro', 'Please enter your phone number', '请输入您的电话号码');
  String get invalidPhone => _t('invalidPhone', 'Numéro invalide', 'Invalid phone number', '无效的电话号码');
  String get enterPassword => _t('enterPassword', 'Veuillez entrer votre mot de passe', 'Please enter your password', '请输入您的密码');
  String get signIn => _t('signIn', 'Se connecter', 'Sign in', '登录');
  String get signUp => _t('signUp', "S'inscrire", 'Sign up', '注册');
  String get or => _t('or', 'OU', 'OR', '或');
  String get loginError => _t('loginError', 'Erreur de connexion', 'Login error', '登录错误');
  String get wrongCredentials => _t('wrongCredentials', 'Numéro ou mot de passe incorrect', 'Wrong phone number or password', '手机号或密码错误');
  String get networkError => _t('networkError', 'Erreur de connexion. Vérifiez votre internet.', 'Connection error. Check your internet.', '连接错误。请检查网络。');
  String get tooManyAttempts => _t('tooManyAttempts', 'Trop de tentatives. Réessayez plus tard.', 'Too many attempts. Try again later.', '尝试次数过多。请稍后再试。');
  
  // ============================================
  // ACCUEIL
  // ============================================
  String get categories => _t('categories', 'Catégories', 'Categories', '分类');
  String get featuredProducts => _t('featuredProducts', 'Produits en vedette', 'Featured products', '精选产品');
  String get newArrivals => _t('newArrivals', 'Nouveautés', 'New arrivals', '新品');
  String get popularProducts => _t('popularProducts', 'Produits populaires', 'Popular products', '热门产品');
  String get flashSales => _t('flashSales', 'Ventes Flash', 'Flash Sales', '限时特卖');
  String get liveNow => _t('liveNow', 'En direct', 'Live now', '正在直播');
  String get seeAll => _t('seeAll', 'Voir tout', 'See all', '查看全部');
  String get shopNow => _t('shopNow', 'Acheter', 'Shop now', '立即购买');
  String get trending => _t('trending', 'Tendances', 'Trending', '热门趋势');
  String get recommended => _t('recommended', 'Recommandé', 'Recommended', '推荐');
  String get suggestionsForYou => _t('suggestionsForYou', 'Suggestions pour vous', 'Suggestions for you', '为您推荐');
  String get allProducts => _t('allProducts', 'Tous les articles', 'All products', '所有商品');
  String get flashSalesUpTo => _t('flashSalesUpTo', 'Jusqu\'à -50% sur des articles sélectionnés', 'Up to 50% off on selected items', '精选商品最高5折');
  String get enjoyNow => _t('enjoyNow', 'En profiter', 'Enjoy now', '立即享受');
  String get watchNow => _t('watchNow', 'Regarder', 'Watch', '观看');
  String get liveInProgress => _t('liveInProgress', 'Live en cours', 'Live in progress', '直播中');
  String get oneVendorLive => _t('oneVendorLive', 'Un vendeur est en direct maintenant !', 'One vendor is live now!', '一位卖家正在直播！');
  String vendorsLive(int count) => _t('vendorsLive', '$count vendeurs en direct !', '$count vendors live!', '$count位卖家正在直播！');
  String get loginToViewOrders => _t('loginToViewOrders', 'Connectez-vous pour voir vos commandes.', 'Log in to view your orders.', '登录查看您的订单');
  String get loginToAccessMessages => _t('loginToAccessMessages', 'Connectez-vous pour accéder aux messages.', 'Log in to access messages.', '登录访问消息');
  
  // ============================================
  // PRODUITS
  // ============================================
  String get product => _t('product', 'Produit', 'Product', '产品');
  String get products => _t('products', 'Produits', 'Products', '产品');
  String get price => _t('price', 'Prix', 'Price', '价格');
  String get quantity => _t('quantity', 'Quantité', 'Quantity', '数量');
  String get description => _t('description', 'Description', 'Description', '描述');
  String get specifications => _t('specifications', 'Spécifications', 'Specifications', '规格');
  String get reviews => _t('reviews', 'Avis', 'Reviews', '评价');
  String get addToCart => _t('addToCart', 'Ajouter au panier', 'Add to cart', '加入购物车');
  String get buyNow => _t('buyNow', 'Acheter maintenant', 'Buy now', '立即购买');
  String get outOfStock => _t('outOfStock', 'Rupture de stock', 'Out of stock', '缺货');
  String get inStock => _t('inStock', 'En stock', 'In stock', '有货');
  String get color => _t('color', 'Couleur', 'Color', '颜色');
  String get size => _t('size', 'Taille', 'Size', '尺码');
  String get productAdded => _t('productAdded', 'Produit ajouté au panier', 'Product added to cart', '产品已加入购物车');
  String get noProducts => _t('noProducts', 'Aucun produit', 'No products', '没有产品');
  String get filter => _t('filter', 'Filtrer', 'Filter', '筛选');
  String get sortBy => _t('sortBy', 'Trier par', 'Sort by', '排序');
  String get priceRange => _t('priceRange', 'Fourchette de prix', 'Price range', '价格范围');
  
  // ============================================
  // PANIER & COMMANDE
  // ============================================
  String get myCart => _t('myCart', 'Mon panier', 'My cart', '我的购物车');
  String get emptyCart => _t('emptyCart', 'Votre panier est vide', 'Your cart is empty', '购物车是空的');
  String get subtotal => _t('subtotal', 'Sous-total', 'Subtotal', '小计');
  String get total => _t('total', 'Total', 'Total', '总计');
  String get checkout => _t('checkout', 'Passer la commande', 'Checkout', '结算');
  String get removeFromCart => _t('removeFromCart', 'Retirer du panier', 'Remove from cart', '从购物车移除');
  String get continueShopping => _t('continueShopping', 'Continuer les achats', 'Continue shopping', '继续购物');
  String get orderPlaced => _t('orderPlaced', 'Commande passée!', 'Order placed!', '订单已下！');
  String get orderConfirmed => _t('orderConfirmed', 'Commande confirmée', 'Order confirmed', '订单已确认');
  String get orderHistory => _t('orderHistory', 'Historique des commandes', 'Order history', '订单历史');
  String get myOrders => _t('myOrders', 'Mes commandes', 'My orders', '我的订单');
  String get orderDetails => _t('orderDetails', 'Détails de la commande', 'Order details', '订单详情');
  String get orderStatus => _t('orderStatus', 'Statut de la commande', 'Order status', '订单状态');
  String get trackOrder => _t('trackOrder', 'Suivre la commande', 'Track order', '跟踪订单');
  
  // ============================================
  // STATUTS DE COMMANDE
  // ============================================
  String get pending => _t('pending', 'En attente', 'Pending', '待处理');
  String get confirmed => _t('confirmed', 'Confirmée', 'Confirmed', '已确认');
  String get processing => _t('processing', 'En préparation', 'Processing', '处理中');
  String get shipped => _t('shipped', 'Expédiée', 'Shipped', '已发货');
  String get delivered => _t('delivered', 'Livrée', 'Delivered', '已送达');
  String get cancelled => _t('cancelled', 'Annulée', 'Cancelled', '已取消');
  
  // ============================================
  // LIVRAISON
  // ============================================
  String get deliveryMode => _t('deliveryMode', 'Mode de récupération', 'Delivery mode', '配送方式');
  String get pickupInStore => _t('pickupInStore', 'Retrait en boutique', 'Pickup in store', '门店自取');
  String get vendorDelivery => _t('vendorDelivery', 'Livraison vendeur', 'Vendor delivery', '卖家配送');
  String get aldiDelivery => _t('aldiDelivery', 'Livreur AlDi', 'AlDi delivery', 'AlDi配送');
  String get deliveryAddress => _t('deliveryAddress', 'Adresse de livraison', 'Delivery address', '配送地址');
  String get deliveryFee => _t('deliveryFee', 'Frais de livraison', 'Delivery fee', '配送费');
  String get freeDelivery => _t('freeDelivery', 'Livraison gratuite', 'Free delivery', '免费配送');
  String get estimatedDelivery => _t('estimatedDelivery', 'Livraison estimée', 'Estimated delivery', '预计送达');
  String get deliveryTracking => _t('deliveryTracking', 'Suivi de livraison', 'Delivery tracking', '配送跟踪');
  String get deliveryInProgress => _t('deliveryInProgress', 'Livraison en cours', 'Delivery in progress', '配送中');
  
  // ============================================
  // PAIEMENT
  // ============================================
  String get payment => _t('payment', 'Paiement', 'Payment', '付款');
  String get paymentMethod => _t('paymentMethod', 'Mode de paiement', 'Payment method', '付款方式');
  String get cash => _t('cash', 'Espèces', 'Cash', '现金');
  String get mobileMoney => _t('mobileMoney', 'Mobile Money', 'Mobile Money', '移动支付');
  String get payOnDelivery => _t('payOnDelivery', 'Paiement à la livraison', 'Pay on delivery', '货到付款');
  String get payNow => _t('payNow', 'Payer maintenant', 'Pay now', '立即付款');
  
  // ============================================
  // BOUTIQUE
  // ============================================
  String get shop => _t('shop', 'Boutique', 'Shop', '店铺');
  String get shops => _t('shops', 'Boutiques', 'Shops', '店铺');
  String get myShop => _t('myShop', 'Ma boutique', 'My shop', '我的店铺');
  String get shopName => _t('shopName', 'Nom de la boutique', 'Shop name', '店铺名称');
  String get shopAddress => _t('shopAddress', 'Adresse de la boutique', 'Shop address', '店铺地址');
  String get shopPhone => _t('shopPhone', 'Téléphone de la boutique', 'Shop phone', '店铺电话');
  String get followShop => _t('followShop', 'Suivre la boutique', 'Follow shop', '关注店铺');
  String get following => _t('following', 'Abonné', 'Following', '已关注');
  String get followers => _t('followers', 'Abonnés', 'Followers', '粉丝');
  String get certified => _t('certified', 'Certifié', 'Certified', '已认证');
  
  // ============================================
  // VENDEUR
  // ============================================
  String get dashboard => _t('dashboard', 'Tableau de bord', 'Dashboard', '仪表盘');
  String get orders => _t('orders', 'Commandes', 'Orders', '订单');
  String get sales => _t('sales', 'Ventes', 'Sales', '销售');
  String get revenue => _t('revenue', 'Revenus', 'Revenue', '收入');
  String get addProduct => _t('addProduct', 'Ajouter un produit', 'Add product', '添加产品');
  String get editProduct => _t('editProduct', 'Modifier le produit', 'Edit product', '编辑产品');
  String get manageProducts => _t('manageProducts', 'Gérer les produits', 'Manage products', '管理产品');
  String get manageOrders => _t('manageOrders', 'Gérer les commandes', 'Manage orders', '管理订单');
  String get goLive => _t('goLive', 'Démarrer un Live', 'Go Live', '开始直播');
  String get statistics => _t('statistics', 'Statistiques', 'Statistics', '统计');
  
  // ============================================
  // LIVE STREAMING
  // ============================================
  String get live => _t('live', 'Live', 'Live', '直播');
  String get liveStreaming => _t('liveStreaming', 'Diffusion en direct', 'Live streaming', '直播');
  String get startLive => _t('startLive', 'Démarrer le Live', 'Start Live', '开始直播');
  String get endLive => _t('endLive', 'Terminer le Live', 'End Live', '结束直播');
  String get viewers => _t('viewers', 'Spectateurs', 'Viewers', '观众');
  String get liveTitle => _t('liveTitle', 'Titre du Live', 'Live title', '直播标题');
  String get joinLive => _t('joinLive', 'Rejoindre le Live', 'Join Live', '加入直播');
  String get liveEnded => _t('liveEnded', 'Le Live est terminé', 'Live has ended', '直播已结束');
  
  // ============================================
  // PROFIL & PARAMÈTRES
  // ============================================
  String get editProfile => _t('editProfile', 'Modifier le profil', 'Edit profile', '编辑资料');
  String get changePassword => _t('changePassword', 'Changer le mot de passe', 'Change password', '修改密码');
  String get language => _t('language', 'Langue', 'Language', '语言');
  String get notificationSettings => _t('notificationSettings', 'Paramètres de notification', 'Notification settings', '通知设置');
  String get privacyPolicy => _t('privacyPolicy', 'Politique de confidentialité', 'Privacy policy', '隐私政策');
  String get termsOfService => _t('termsOfService', 'Conditions d\'utilisation', 'Terms of service', '服务条款');
  String get helpCenter => _t('helpCenter', 'Centre d\'aide', 'Help center', '帮助中心');
  String get contactUs => _t('contactUs', 'Nous contacter', 'Contact us', '联系我们');
  String get rateApp => _t('rateApp', 'Noter l\'application', 'Rate app', '评价应用');
  String get shareApp => _t('shareApp', 'Partager l\'application', 'Share app', '分享应用');
  String get deleteAccount => _t('deleteAccount', 'Supprimer le compte', 'Delete account', '删除账户');
  String get selectLanguageInfo => _t('selectLanguageInfo', 'Sélectionnez la langue de l\'application. Ce changement affectera toute l\'interface.', 'Select app language. This change will affect the entire interface.', '选择应用语言。此更改将影响整个界面。');
  String get availableLanguages => _t('availableLanguages', 'Langues disponibles', 'Available languages', '可用语言');
  
  // ============================================
  // MESSAGES D'ERREUR
  // ============================================
  String get errorOccurred => _t('errorOccurred', 'Une erreur s\'est produite', 'An error occurred', '发生错误');
  String get noInternet => _t('noInternet', 'Pas de connexion Internet', 'No internet connection', '无网络连接');
  String get connectionError => _t('connectionError', 'Erreur de connexion', 'Connection error', '连接错误');
  String get tryAgain => _t('tryAgain', 'Veuillez réessayer', 'Please try again', '请重试');
  String get sessionExpired => _t('sessionExpired', 'Session expirée', 'Session expired', '会话已过期');
  String get permissionDenied => _t('permissionDenied', 'Permission refusée', 'Permission denied', '权限被拒绝');
  String get serverError => _t('serverError', 'Erreur du serveur', 'Server error', '服务器错误');
  
  // ============================================
  // MESSAGES DE SUCCÈS
  // ============================================
  String get success => _t('success', 'Succès', 'Success', '成功');
  String get savedSuccessfully => _t('savedSuccessfully', 'Enregistré avec succès', 'Saved successfully', '保存成功');
  String get deletedSuccessfully => _t('deletedSuccessfully', 'Supprimé avec succès', 'Deleted successfully', '删除成功');
  String get updatedSuccessfully => _t('updatedSuccessfully', 'Mis à jour avec succès', 'Updated successfully', '更新成功');
  
  // ============================================
  // DIVERS
  // ============================================
  String get currency => _t('currency', 'FCFA', 'FCFA', 'FCFA');
  String get free => _t('free', 'Gratuit', 'Free', '免费');
  String get discount => _t('discount', 'Réduction', 'Discount', '折扣');
  String get off => _t('off', 'de réduction', 'off', '优惠');
  String get new_ => _t('new_', 'Nouveau', 'New', '新');
  String get hot => _t('hot', 'Tendance', 'Hot', '热门');
  String get sale => _t('sale', 'Promo', 'Sale', '促销');
  String get share => _t('share', 'Partager', 'Share', '分享');
  String get copy => _t('copy', 'Copier', 'Copy', '复制');
  String get copied => _t('copied', 'Copié!', 'Copied!', '已复制！');
  String get noResults => _t('noResults', 'Aucun résultat', 'No results', '没有结果');
  String get seeMore => _t('seeMore', 'Voir plus', 'See more', '查看更多');
  String get seeLess => _t('seeLess', 'Voir moins', 'See less', '收起');
  String get today => _t('today', 'Aujourd\'hui', 'Today', '今天');
  String get yesterday => _t('yesterday', 'Hier', 'Yesterday', '昨天');
  String get online => _t('online', 'En ligne', 'Online', '在线');
  String get offline => _t('offline', 'Hors ligne', 'Offline', '离线');
  
  // ============================================
  // LOCALISATION
  // ============================================
  String get location => _t('location', 'Localisation', 'Location', '位置');
  String get detectLocation => _t('detectLocation', 'Détecter ma position', 'Detect my location', '检测我的位置');
  String get address => _t('address', 'Adresse', 'Address', '地址');
  String get city => _t('city', 'Ville', 'City', '城市');
  String get positionDetected => _t('positionDetected', 'Position détectée', 'Position detected', '位置已检测');
  String get enableGps => _t('enableGps', 'Activez le GPS', 'Enable GPS', '启用GPS');
  
  // ============================================
  // HELPER METHOD
  // ============================================
  String _t(String key, String fr, String en, String zh) {
    switch (languageCode) {
      case 'en':
        return en;
      case 'zh':
        return zh;
      case 'fr':
      default:
        return fr;
    }
  }
}
