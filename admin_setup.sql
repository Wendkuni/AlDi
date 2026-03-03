-- ============================================
-- TABLES POUR LE SYSTÈME D'ADMINISTRATION
-- ============================================

-- Table des administrateurs
CREATE TABLE IF NOT EXISTS admins (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  email TEXT UNIQUE NOT NULL,
  full_name TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'admin',
  avatar_url TEXT,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  last_login_at TIMESTAMP WITH TIME ZONE,
  created_by UUID REFERENCES admins(id),
  permissions JSONB DEFAULT '{}'::JSONB,
  metadata JSONB,
  
  CONSTRAINT admin_role_check CHECK (role IN ('super_admin', 'admin', 'moderator'))
);

-- Table des logs d'actions admin
CREATE TABLE IF NOT EXISTS admin_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  admin_id UUID REFERENCES admins(id) ON DELETE SET NULL,
  action TEXT NOT NULL,
  category TEXT NOT NULL,
  target_type TEXT,
  target_id TEXT,
  changes JSONB,
  ip_address TEXT,
  user_agent TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  description TEXT
);

-- Table des sessions admin
CREATE TABLE IF NOT EXISTS admin_sessions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  admin_id UUID REFERENCES admins(id) ON DELETE CASCADE,
  admin_email TEXT NOT NULL,
  admin_name TEXT NOT NULL,
  login_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  logout_at TIMESTAMP WITH TIME ZONE,
  ip_address TEXT,
  user_agent TEXT,
  is_active BOOLEAN DEFAULT TRUE
);

-- Table pour les statistiques du dashboard
CREATE TABLE IF NOT EXISTS dashboard_stats (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  date DATE NOT NULL DEFAULT CURRENT_DATE,
  total_users INTEGER DEFAULT 0,
  total_vendors INTEGER DEFAULT 0,
  total_products INTEGER DEFAULT 0,
  total_orders INTEGER DEFAULT 0,
  total_revenue NUMERIC(15,2) DEFAULT 0,
  pending_orders INTEGER DEFAULT 0,
  completed_orders INTEGER DEFAULT 0,
  cancelled_orders INTEGER DEFAULT 0,
  new_users_today INTEGER DEFAULT 0,
  new_orders_today INTEGER DEFAULT 0,
  metadata JSONB,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  
  UNIQUE(date)
);

-- ============================================
-- INDEXES
-- ============================================

CREATE INDEX IF NOT EXISTS idx_admins_email ON admins(email);
CREATE INDEX IF NOT EXISTS idx_admins_role ON admins(role);
CREATE INDEX IF NOT EXISTS idx_admins_active ON admins(is_active) WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_admin_logs_admin ON admin_logs(admin_id);
CREATE INDEX IF NOT EXISTS idx_admin_logs_category ON admin_logs(category);
CREATE INDEX IF NOT EXISTS idx_admin_logs_action ON admin_logs(action);
CREATE INDEX IF NOT EXISTS idx_admin_logs_created ON admin_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_admin_logs_target ON admin_logs(target_type, target_id);

CREATE INDEX IF NOT EXISTS idx_admin_sessions_admin ON admin_sessions(admin_id);
CREATE INDEX IF NOT EXISTS idx_admin_sessions_active ON admin_sessions(is_active) WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_admin_sessions_login ON admin_sessions(login_at DESC);

CREATE INDEX IF NOT EXISTS idx_dashboard_stats_date ON dashboard_stats(date DESC);

-- ============================================
-- FONCTIONS ET TRIGGERS
-- ============================================

-- Fonction pour mettre à jour updated_at sur admins
DROP TRIGGER IF EXISTS update_admins_updated_at ON admins;
CREATE TRIGGER update_admins_updated_at BEFORE UPDATE ON admins
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Fonction pour calculer les statistiques quotidiennes
CREATE OR REPLACE FUNCTION calculate_daily_stats()
RETURNS void AS $$
DECLARE
  today DATE := CURRENT_DATE;
BEGIN
  INSERT INTO dashboard_stats (
    date,
    total_users,
    total_vendors,
    total_products,
    total_orders,
    total_revenue,
    pending_orders,
    completed_orders,
    cancelled_orders,
    new_users_today,
    new_orders_today
  )
  SELECT
    today,
    (SELECT COUNT(*) FROM users),
    (SELECT COUNT(*) FROM users WHERE user_type IN ('vendor', 'premium_vendor')),
    (SELECT COUNT(*) FROM products WHERE is_available = TRUE),
    (SELECT COUNT(*) FROM orders),
    (SELECT COALESCE(SUM(total_amount), 0) FROM orders WHERE is_paid = TRUE),
    (SELECT COUNT(*) FROM orders WHERE status = 'pending'),
    (SELECT COUNT(*) FROM orders WHERE status = 'delivered'),
    (SELECT COUNT(*) FROM orders WHERE status = 'cancelled'),
    (SELECT COUNT(*) FROM users WHERE DATE(created_at) = today),
    (SELECT COUNT(*) FROM orders WHERE DATE(created_at) = today)
  ON CONFLICT (date) DO UPDATE SET
    total_users = EXCLUDED.total_users,
    total_vendors = EXCLUDED.total_vendors,
    total_products = EXCLUDED.total_products,
    total_orders = EXCLUDED.total_orders,
    total_revenue = EXCLUDED.total_revenue,
    pending_orders = EXCLUDED.pending_orders,
    completed_orders = EXCLUDED.completed_orders,
    cancelled_orders = EXCLUDED.cancelled_orders,
    new_users_today = EXCLUDED.new_users_today,
    new_orders_today = EXCLUDED.new_orders_today;
END;
$$ LANGUAGE plpgsql;

-- ============================================
-- ROW LEVEL SECURITY (RLS)
-- ============================================

ALTER TABLE admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE admin_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE admin_sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE dashboard_stats ENABLE ROW LEVEL SECURITY;

-- Politiques pour admins
DROP POLICY IF EXISTS "Admins can view all admins" ON admins;
CREATE POLICY "Admins can view all admins" ON admins
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND is_active = TRUE
        )
    );

CREATE POLICY "Super admins can insert admins" ON admins
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND role = 'super_admin' AND is_active = TRUE
        )
    );

CREATE POLICY "Admins can update their own profile" ON admins
    FOR UPDATE USING (id = auth.uid());

CREATE POLICY "Super admins can update all admins" ON admins
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND role = 'super_admin' AND is_active = TRUE
        )
    );

CREATE POLICY "Super admins can delete admins" ON admins
    FOR DELETE USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND role = 'super_admin' AND is_active = TRUE
        )
    );

-- Politiques pour admin_logs (lecture seule pour tous les admins)
CREATE POLICY "Admins can view logs" ON admin_logs
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND is_active = TRUE
        )
    );

CREATE POLICY "System can insert logs" ON admin_logs
    FOR INSERT WITH CHECK (TRUE);

-- Politiques pour admin_sessions
CREATE POLICY "Admins can view all sessions" ON admin_sessions
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND is_active = TRUE
        )
    );

CREATE POLICY "Admins can create their own sessions" ON admin_sessions
    FOR INSERT WITH CHECK (admin_id = auth.uid());

CREATE POLICY "Admins can update their own sessions" ON admin_sessions
    FOR UPDATE USING (admin_id = auth.uid());

-- Politiques pour dashboard_stats (lecture seule)
CREATE POLICY "Admins can view stats" ON dashboard_stats
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM admins 
            WHERE id = auth.uid() AND is_active = TRUE
        )
    );

-- ============================================
-- DONNÉES INITIALES
-- ============================================

-- Créer le premier super admin
INSERT INTO admins (
  id,
  email,
  full_name,
  role,
  is_active
) VALUES (
  '7d9b334a-d686-4a39-b80d-09d2cf861d1f',
  'antoinekonate@gmail.com',
  'Antoine Konaté',
  'super_admin',
  TRUE
) ON CONFLICT (email) DO NOTHING;

-- Exemple de permissions par défaut
UPDATE admins SET permissions = '{
  "users": {"view": true, "create": true, "update": true, "delete": true},
  "products": {"view": true, "create": true, "update": true, "delete": true},
  "orders": {"view": true, "update": true, "cancel": true},
  "payments": {"view": true, "refund": true},
  "reports": {"view": true, "export": true},
  "settings": {"view": true, "update": true},
  "admins": {"view": true, "create": true, "update": true, "delete": true}
}'::JSONB
WHERE role = 'super_admin';

UPDATE admins SET permissions = '{
  "users": {"view": true, "create": false, "update": true, "delete": false},
  "products": {"view": true, "create": false, "update": true, "delete": false},
  "orders": {"view": true, "update": true, "cancel": false},
  "payments": {"view": true, "refund": false},
  "reports": {"view": true, "export": false},
  "settings": {"view": true, "update": false},
  "admins": {"view": true, "create": false, "update": false, "delete": false}
}'::JSONB
WHERE role = 'admin' AND permissions IS NULL;

UPDATE admins SET permissions = '{
  "users": {"view": true, "create": false, "update": false, "delete": false},
  "products": {"view": true, "create": false, "update": true, "delete": false},
  "orders": {"view": true, "update": false, "cancel": false},
  "payments": {"view": true, "refund": false},
  "reports": {"view": true, "export": false},
  "settings": {"view": false, "update": false},
  "admins": {"view": false, "create": false, "update": false, "delete": false}
}'::JSONB
WHERE role = 'moderator' AND permissions IS NULL;

-- ============================================
-- VUES UTILES POUR LE DASHBOARD
-- ============================================

-- Vue pour les statistiques en temps réel
CREATE OR REPLACE VIEW admin_dashboard_overview AS
SELECT
  (SELECT COUNT(*) FROM users) as total_users,
  (SELECT COUNT(*) FROM users WHERE user_type IN ('vendor', 'premium_vendor')) as total_vendors,
  (SELECT COUNT(*) FROM products WHERE is_available = TRUE) as total_products,
  (SELECT COUNT(*) FROM orders) as total_orders,
  (SELECT COALESCE(SUM(total_amount), 0) FROM orders WHERE is_paid = TRUE) as total_revenue,
  (SELECT COUNT(*) FROM orders WHERE status = 'pending') as pending_orders,
  (SELECT COUNT(*) FROM orders WHERE status = 'delivered') as completed_orders,
  (SELECT COUNT(*) FROM orders WHERE status = 'cancelled') as cancelled_orders,
  (SELECT COUNT(*) FROM users WHERE DATE(created_at) = CURRENT_DATE) as new_users_today,
  (SELECT COUNT(*) FROM orders WHERE DATE(created_at) = CURRENT_DATE) as new_orders_today,
  (SELECT COUNT(*) FROM admin_sessions WHERE is_active = TRUE) as active_admin_sessions;

-- Vue pour l'activité récente
CREATE OR REPLACE VIEW admin_recent_activity AS
SELECT 
  al.id,
  al.action,
  al.category,
  al.description,
  al.created_at,
  a.full_name as admin_name,
  a.email as admin_email
FROM admin_logs al
LEFT JOIN admins a ON al.admin_id = a.id
ORDER BY al.created_at DESC
LIMIT 100;

-- Vue pour les admins connectés
CREATE OR REPLACE VIEW admin_active_sessions_view AS
SELECT 
  s.id,
  s.admin_id,
  s.admin_email,
  s.admin_name,
  s.login_at,
  s.ip_address,
  s.is_active,
  a.role,
  a.avatar_url,
  EXTRACT(EPOCH FROM (NOW() - s.login_at)) as session_duration_seconds
FROM admin_sessions s
JOIN admins a ON s.admin_id = a.id
WHERE s.is_active = TRUE
ORDER BY s.login_at DESC;

-- Donner accès aux vues pour les admins
ALTER VIEW admin_dashboard_overview OWNER TO postgres;
ALTER VIEW admin_recent_activity OWNER TO postgres;
ALTER VIEW admin_active_sessions_view OWNER TO postgres;

-- ============================================
-- FONCTIONS UTILES
-- ============================================

-- Fonction pour obtenir les statistiques d'un admin
CREATE OR REPLACE FUNCTION get_admin_stats(admin_uuid UUID)
RETURNS TABLE (
  total_actions BIGINT,
  actions_today BIGINT,
  last_login TIMESTAMP WITH TIME ZONE,
  sessions_count BIGINT
) AS $$
BEGIN
  RETURN QUERY
  SELECT
    (SELECT COUNT(*) FROM admin_logs WHERE admin_id = admin_uuid),
    (SELECT COUNT(*) FROM admin_logs WHERE admin_id = admin_uuid AND DATE(created_at) = CURRENT_DATE),
    (SELECT MAX(login_at) FROM admin_sessions WHERE admin_id = admin_uuid),
    (SELECT COUNT(*) FROM admin_sessions WHERE admin_id = admin_uuid);
END;
$$ LANGUAGE plpgsql;

COMMENT ON TABLE admins IS 'Table des administrateurs du système avec leurs rôles et permissions';
COMMENT ON TABLE admin_logs IS 'Logs de toutes les actions effectuées par les administrateurs';
COMMENT ON TABLE admin_sessions IS 'Historique des sessions de connexion des administrateurs';
COMMENT ON TABLE dashboard_stats IS 'Statistiques quotidiennes pour le tableau de bord';
