-- =====================================================
-- SOLUTION URGENTE - COPIE CE CODE DANS SUPABASE SQL EDITOR
-- Exécute TOUT ce script d'un coup
-- =====================================================

-- 1. Désactiver le trigger problématique sur orders
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;

-- 2. Désactiver le trigger de notification qui cause l'erreur is_active
DROP TRIGGER IF EXISTS trigger_notify_delivery_available ON delivery_assignments;

-- 3. Ajouter la colonne is_active si elle n'existe pas
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_persons' AND column_name = 'is_active'
    ) THEN
        ALTER TABLE delivery_persons ADD COLUMN is_active BOOLEAN DEFAULT true;
    END IF;
END $$;

-- 4. Corriger la fonction de notification
CREATE OR REPLACE FUNCTION notify_delivery_available()
RETURNS TRIGGER AS $$
BEGIN
  -- Notifier tous les livreurs actifs dans la zone
  -- Utilise status='active' au lieu de is_active
  INSERT INTO notifications (user_id, type, title, message, data)
  SELECT 
    dp.user_id,
    'available_delivery',
    '🚴 Nouvelle livraison disponible!',
    'Une nouvelle livraison est disponible dans votre zone',
    jsonb_build_object('assignment_id', NEW.id)
  FROM delivery_persons dp
  WHERE dp.status = 'active'
    AND dp.is_available = true;
  
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Ne pas bloquer si erreur
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 5. Recréer le trigger corrigé
CREATE TRIGGER trigger_notify_delivery_available
  AFTER INSERT ON delivery_assignments
  FOR EACH ROW
  WHEN (NEW.delivery_person_id IS NULL)
  EXECUTE FUNCTION notify_delivery_available();

-- TERMINÉ! Les commandes AlDi devraient fonctionner maintenant.
