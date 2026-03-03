-- ============================================
-- Attribuer le rôle super admin à un utilisateur
-- ============================================

-- Mettre à jour l'utilisateur existant pour lui donner le rôle super_admin
UPDATE admins SET 
  role = 'super_admin',
  is_active = TRUE,
  full_name = 'Antoine Konaté'
WHERE id = '7d9b334a-d686-4a39-b80d-09d2cf861d1f' 
   OR email = 'antoinekonate@gmail.com';

-- Attribuer toutes les permissions au super admin
UPDATE admins SET permissions = '{
  "users": {"view": true, "create": true, "update": true, "delete": true},
  "products": {"view": true, "create": true, "update": true, "delete": true},
  "orders": {"view": true, "update": true, "cancel": true},
  "payments": {"view": true, "refund": true},
  "reports": {"view": true, "export": true},
  "settings": {"view": true, "update": true},
  "admins": {"view": true, "create": true, "update": true, "delete": true}
}'::JSONB
WHERE email = 'antoinekonate@gmail.com';

-- Vérifier que ça a marché
SELECT id, email, full_name, role, is_active, created_at 
FROM admins 
WHERE email = 'antoinekonate@gmail.com';
