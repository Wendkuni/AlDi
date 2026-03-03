-- ============================================
-- YIIKA - Mise à jour de la table Orders
-- ============================================
-- Exécutez ce script dans Supabase SQL Editor
-- ============================================

-- Ajouter les colonnes manquantes à la table orders
ALTER TABLE public.orders 
ADD COLUMN IF NOT EXISTS delivery_mode TEXT DEFAULT 'pickup',
ADD COLUMN IF NOT EXISTS shop_id UUID REFERENCES public.shops(id),
ADD COLUMN IF NOT EXISTS delivery_fee NUMERIC(10,2) DEFAULT 0,
ADD COLUMN IF NOT EXISTS notes TEXT,
ADD COLUMN IF NOT EXISTS delivery_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS delivery_longitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS pickup_address TEXT,
ADD COLUMN IF NOT EXISTS pickup_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS pickup_longitude DOUBLE PRECISION;

-- Renommer delivery_type en delivery_mode si nécessaire (ignorer si erreur)
-- ALTER TABLE public.orders RENAME COLUMN delivery_type TO delivery_mode;

-- Mettre à jour la contrainte de status pour inclure plus d'états
ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS order_status_check;
ALTER TABLE public.orders ADD CONSTRAINT order_status_check 
CHECK (status IN (
  'pending',           -- En attente de confirmation
  'confirmed',         -- Confirmée par le vendeur
  'preparing',         -- En préparation
  'ready_for_pickup',  -- Prête pour retrait/livraison
  'assigned',          -- Assignée à un livreur
  'picked_up',         -- Récupérée par le livreur
  'in_transit',        -- En cours de livraison
  'delivered',         -- Livrée
  'completed',         -- Terminée (paiement reçu)
  'cancelled',         -- Annulée
  'refunded'           -- Remboursée
));

-- Ajouter contrainte delivery_mode
ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS delivery_mode_check;
ALTER TABLE public.orders ADD CONSTRAINT delivery_mode_check 
CHECK (delivery_mode IN ('pickup', 'vendor_delivery', 'aldi_delivery'));

-- ============================================
-- Table delivery_assignments (assignation des livreurs)
-- ============================================
CREATE TABLE IF NOT EXISTS public.delivery_assignments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  delivery_person_id UUID REFERENCES public.delivery_persons(id),
  
  -- Statut de la livraison
  status TEXT NOT NULL DEFAULT 'pending',
  
  -- Adresse de récupération (boutique)
  pickup_address TEXT,
  pickup_latitude DOUBLE PRECISION,
  pickup_longitude DOUBLE PRECISION,
  
  -- Adresse de livraison (client)
  delivery_address TEXT,
  delivery_latitude DOUBLE PRECISION,
  delivery_longitude DOUBLE PRECISION,
  
  -- Frais et temps
  delivery_fee NUMERIC(10,2) DEFAULT 0,
  estimated_duration_minutes INTEGER,
  actual_duration_minutes INTEGER,
  
  -- Position actuelle du livreur (mise à jour en temps réel)
  current_latitude DOUBLE PRECISION,
  current_longitude DOUBLE PRECISION,
  last_location_update TIMESTAMP WITH TIME ZONE,
  
  -- Timestamps
  assigned_at TIMESTAMP WITH TIME ZONE,
  picked_up_at TIMESTAMP WITH TIME ZONE,
  delivered_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  
  CONSTRAINT delivery_status_check CHECK (status IN (
    'pending',        -- En attente d'un livreur
    'assigned',       -- Assignée à un livreur
    'going_to_pickup', -- Livreur en route vers la boutique
    'at_pickup',      -- Livreur arrivé à la boutique
    'picked_up',      -- Colis récupéré
    'in_transit',     -- En cours de livraison
    'at_delivery',    -- Livreur arrivé chez le client
    'delivered',      -- Livré
    'cancelled'       -- Annulé
  ))
);

-- Index pour les recherches rapides
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_order ON public.delivery_assignments(order_id);
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_person ON public.delivery_assignments(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_delivery_assignments_status ON public.delivery_assignments(status);

-- ============================================
-- Table delivery_persons (mise à jour)
-- ============================================
ALTER TABLE public.delivery_persons
ADD COLUMN IF NOT EXISTS current_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS current_longitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS last_location_update TIMESTAMP WITH TIME ZONE,
ADD COLUMN IF NOT EXISTS is_available BOOLEAN DEFAULT true,
ADD COLUMN IF NOT EXISTS max_concurrent_deliveries INTEGER DEFAULT 5,
ADD COLUMN IF NOT EXISTS current_deliveries_count INTEGER DEFAULT 0;

-- ============================================
-- Politiques RLS pour delivery_assignments
-- ============================================
ALTER TABLE public.delivery_assignments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Livreurs peuvent voir leurs assignations" ON public.delivery_assignments;
DROP POLICY IF EXISTS "Livreurs peuvent mettre à jour leurs assignations" ON public.delivery_assignments;
DROP POLICY IF EXISTS "Vendeurs peuvent voir assignations de leurs commandes" ON public.delivery_assignments;
DROP POLICY IF EXISTS "Clients peuvent voir assignations de leurs commandes" ON public.delivery_assignments;
DROP POLICY IF EXISTS "Admins full access delivery_assignments" ON public.delivery_assignments;

-- Les livreurs peuvent voir leurs propres assignations
CREATE POLICY "Livreurs peuvent voir leurs assignations"
ON public.delivery_assignments FOR SELECT
USING (
  delivery_person_id IN (
    SELECT id FROM public.delivery_persons WHERE user_id = auth.uid()
  )
);

-- Les livreurs peuvent mettre à jour leurs assignations
CREATE POLICY "Livreurs peuvent mettre à jour leurs assignations"
ON public.delivery_assignments FOR UPDATE
USING (
  delivery_person_id IN (
    SELECT id FROM public.delivery_persons WHERE user_id = auth.uid()
  )
);

-- Les vendeurs peuvent voir les assignations de leurs commandes
CREATE POLICY "Vendeurs peuvent voir assignations de leurs commandes"
ON public.delivery_assignments FOR SELECT
USING (
  order_id IN (
    SELECT o.id FROM public.orders o
    JOIN public.shops s ON o.shop_id = s.id
    WHERE s.vendor_id = auth.uid()
  )
);

-- Les clients peuvent voir les assignations de leurs commandes
CREATE POLICY "Clients peuvent voir assignations de leurs commandes"
ON public.delivery_assignments FOR SELECT
USING (
  order_id IN (
    SELECT id FROM public.orders WHERE customer_id = auth.uid()
  )
);

-- Les admins ont accès total
CREATE POLICY "Admins full access delivery_assignments"
ON public.delivery_assignments FOR ALL
USING (
  EXISTS (SELECT 1 FROM public.admins WHERE id = auth.uid() AND is_active = true)
);

-- Permettre l'insertion par le système
CREATE POLICY "System can insert delivery_assignments"
ON public.delivery_assignments FOR INSERT
WITH CHECK (true);

-- ============================================
-- Fonction pour vérifier le nombre de livraisons en cours
-- ============================================
CREATE OR REPLACE FUNCTION check_delivery_limit()
RETURNS TRIGGER AS $$
BEGIN
  IF (
    SELECT COUNT(*) FROM public.delivery_assignments 
    WHERE delivery_person_id = NEW.delivery_person_id 
    AND status NOT IN ('delivered', 'cancelled')
  ) >= (
    SELECT COALESCE(max_concurrent_deliveries, 5) 
    FROM public.delivery_persons 
    WHERE id = NEW.delivery_person_id
  ) THEN
    RAISE EXCEPTION 'Le livreur a atteint sa limite de livraisons simultanées';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS check_delivery_limit_trigger ON public.delivery_assignments;
CREATE TRIGGER check_delivery_limit_trigger
BEFORE INSERT OR UPDATE ON public.delivery_assignments
FOR EACH ROW
WHEN (NEW.delivery_person_id IS NOT NULL AND NEW.status = 'assigned')
EXECUTE FUNCTION check_delivery_limit();

-- ============================================
-- Activer Realtime pour le suivi GPS
-- ============================================
-- Ajouter à la publication realtime (ignorer si déjà présent)
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.delivery_assignments;
EXCEPTION
  WHEN duplicate_object THEN
    RAISE NOTICE 'Table delivery_assignments already in publication supabase_realtime';
END $$;

-- ============================================
-- Vérification
-- ============================================
SELECT 
  column_name, 
  data_type 
FROM information_schema.columns 
WHERE table_name = 'orders' AND table_schema = 'public'
ORDER BY ordinal_position;

SELECT 
  column_name, 
  data_type 
FROM information_schema.columns 
WHERE table_name = 'delivery_assignments' AND table_schema = 'public'
ORDER BY ordinal_position;

-- ============================================
-- FIN - Exécutez ce script dans Supabase SQL Editor
-- ============================================
