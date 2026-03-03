-- ============================================
-- SCRIPT MINIMAL: Système de Livraison AlDi
-- Version corrigée pour votre base de données
-- ============================================

-- 1. Table des profils livreurs
CREATE TABLE IF NOT EXISTS delivery_persons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    photo_url TEXT,
    vehicle_type VARCHAR(20) NOT NULL DEFAULT 'moto',
    vehicle_plate VARCHAR(20),
    primary_zone VARCHAR(100),
    coverage_radius_km DECIMAL(5, 2) DEFAULT 10,
    id_card_url TEXT,
    id_card_verified BOOLEAN DEFAULT FALSE,
    status VARCHAR(20) DEFAULT 'active',
    is_available BOOLEAN DEFAULT FALSE,
    current_latitude DECIMAL(10, 8),
    current_longitude DECIMAL(11, 8),
    last_location_update TIMESTAMPTZ,
    total_deliveries INTEGER DEFAULT 0,
    rating DECIMAL(2, 1) DEFAULT 5.0,
    total_ratings INTEGER DEFAULT 0,
    total_earnings DECIMAL(10, 2) DEFAULT 0,
    pending_earnings DECIMAL(10, 2) DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index
CREATE INDEX IF NOT EXISTS idx_dp_user ON delivery_persons(user_id);
CREATE INDEX IF NOT EXISTS idx_dp_status ON delivery_persons(status);
CREATE INDEX IF NOT EXISTS idx_dp_available ON delivery_persons(is_available);

-- 2. Ajouter colonnes à orders si nécessaire
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_mode VARCHAR(20) DEFAULT 'vendor_delivery';
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_address JSONB;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_fee DECIMAL(10,2);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS shop_id UUID;

-- 3. Table des assignations de livraison (delivery_person_id NULLABLE)
CREATE TABLE IF NOT EXISTS delivery_assignments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    delivery_person_id UUID REFERENCES delivery_persons(id),
    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    pickup_address TEXT,
    pickup_latitude DECIMAL(10, 8),
    pickup_longitude DECIMAL(11, 8),
    delivery_address TEXT,
    delivery_latitude DECIMAL(10, 8),
    delivery_longitude DECIMAL(11, 8),
    distance_km DECIMAL(5, 2),
    delivery_fee DECIMAL(10, 2) DEFAULT 500,
    delivery_person_share DECIMAL(10, 2),
    platform_share DECIMAL(10, 2),
    estimated_duration_minutes INTEGER DEFAULT 30,
    assigned_at TIMESTAMPTZ,
    accepted_at TIMESTAMPTZ,
    picked_up_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    pickup_notes TEXT,
    delivery_notes TEXT,
    cancellation_reason TEXT,
    delivery_photo_url TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index
CREATE INDEX IF NOT EXISTS idx_da_order ON delivery_assignments(order_id);
CREATE INDEX IF NOT EXISTS idx_da_person ON delivery_assignments(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_da_status ON delivery_assignments(status);
CREATE INDEX IF NOT EXISTS idx_da_pending ON delivery_assignments(status) WHERE status = 'pending';

-- 4. Table de suivi GPS
CREATE TABLE IF NOT EXISTS delivery_tracking (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id UUID NOT NULL REFERENCES delivery_assignments(id) ON DELETE CASCADE,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    speed DECIMAL(5, 2),
    heading DECIMAL(5, 2),
    accuracy DECIMAL(6, 2),
    recorded_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_dt_assignment ON delivery_tracking(assignment_id);

-- ============================================
-- POLITIQUES RLS
-- ============================================

ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_tracking ENABLE ROW LEVEL SECURITY;

-- Supprimer toutes les anciennes politiques
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN 
        SELECT policyname, tablename FROM pg_policies 
        WHERE tablename IN ('delivery_persons', 'delivery_assignments', 'delivery_tracking')
    LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON %I', pol.policyname, pol.tablename);
    END LOOP;
END $$;

-- delivery_persons
CREATE POLICY "dp_select" ON delivery_persons FOR SELECT USING (true);
CREATE POLICY "dp_insert" ON delivery_persons FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY "dp_update" ON delivery_persons FOR UPDATE USING (user_id = auth.uid());

-- delivery_assignments - SELECT
CREATE POLICY "da_select_client" ON delivery_assignments FOR SELECT USING (
    EXISTS (SELECT 1 FROM orders WHERE orders.id = order_id AND orders.customer_id = auth.uid())
);

CREATE POLICY "da_select_delivery" ON delivery_assignments FOR SELECT USING (
    delivery_person_id IN (SELECT id FROM delivery_persons WHERE user_id = auth.uid())
);

CREATE POLICY "da_select_pending" ON delivery_assignments FOR SELECT USING (
    status = 'pending' AND delivery_person_id IS NULL
    AND EXISTS (SELECT 1 FROM delivery_persons WHERE user_id = auth.uid() AND status = 'active')
);

-- delivery_assignments - INSERT
CREATE POLICY "da_insert" ON delivery_assignments FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- delivery_assignments - UPDATE
CREATE POLICY "da_update_own" ON delivery_assignments FOR UPDATE USING (
    delivery_person_id IN (SELECT id FROM delivery_persons WHERE user_id = auth.uid())
);

CREATE POLICY "da_update_pending" ON delivery_assignments FOR UPDATE USING (
    status = 'pending' AND delivery_person_id IS NULL
    AND EXISTS (SELECT 1 FROM delivery_persons WHERE user_id = auth.uid() AND status = 'active')
);

-- delivery_tracking
CREATE POLICY "dt_select" ON delivery_tracking FOR SELECT USING (true);
CREATE POLICY "dt_insert" ON delivery_tracking FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM delivery_assignments da 
            JOIN delivery_persons dp ON da.delivery_person_id = dp.id 
            WHERE da.id = assignment_id AND dp.user_id = auth.uid())
);

-- ============================================
-- FONCTIONS
-- ============================================

-- Accepter une livraison
CREATE OR REPLACE FUNCTION accept_delivery_assignment(p_assignment_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_dp_id UUID;
BEGIN
    SELECT id INTO v_dp_id FROM delivery_persons 
    WHERE user_id = auth.uid() AND status = 'active';
    
    IF v_dp_id IS NULL THEN
        RAISE EXCEPTION 'Profil livreur non trouvé ou inactif';
    END IF;
    
    UPDATE delivery_assignments
    SET status = 'assigned',
        delivery_person_id = v_dp_id,
        accepted_at = NOW(),
        updated_at = NOW()
    WHERE id = p_assignment_id
    AND delivery_person_id IS NULL
    AND status = 'pending';
    
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Mission non trouvée ou déjà assignée';
    END IF;
    
    UPDATE delivery_persons SET is_available = FALSE WHERE id = v_dp_id;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Mettre à jour le statut
CREATE OR REPLACE FUNCTION update_delivery_status(p_assignment_id UUID, p_status VARCHAR)
RETURNS BOOLEAN AS $$
DECLARE
    v_dp_id UUID;
    v_fee DECIMAL;
    v_share DECIMAL;
    v_order_id UUID;
BEGIN
    SELECT id INTO v_dp_id FROM delivery_persons WHERE user_id = auth.uid();
    
    IF v_dp_id IS NULL THEN
        RAISE EXCEPTION 'Profil livreur non trouvé';
    END IF;
    
    UPDATE delivery_assignments
    SET status = p_status,
        picked_up_at = CASE WHEN p_status = 'picked_up' THEN NOW() ELSE picked_up_at END,
        delivered_at = CASE WHEN p_status = 'delivered' THEN NOW() ELSE delivered_at END,
        updated_at = NOW()
    WHERE id = p_assignment_id AND delivery_person_id = v_dp_id
    RETURNING order_id, delivery_fee INTO v_order_id, v_fee;
    
    IF v_order_id IS NULL THEN
        RAISE EXCEPTION 'Mission non trouvée';
    END IF;
    
    IF p_status = 'delivered' THEN
        v_share := COALESCE(v_fee, 500) * 0.8;
        
        UPDATE delivery_assignments
        SET delivery_person_share = v_share, platform_share = COALESCE(v_fee, 500) * 0.2
        WHERE id = p_assignment_id;
        
        UPDATE delivery_persons
        SET total_deliveries = total_deliveries + 1,
            total_earnings = total_earnings + v_share,
            is_available = TRUE
        WHERE id = v_dp_id;
        
        UPDATE orders SET status = 'delivered' WHERE id = v_order_id;
    END IF;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- TRIGGER pour créer assignation automatiquement
-- ============================================

CREATE OR REPLACE FUNCTION create_delivery_assignment_on_order()
RETURNS TRIGGER AS $$
DECLARE
    v_shop_address TEXT;
    v_delivery_addr TEXT;
    v_delivery_lat DOUBLE PRECISION;
    v_delivery_lon DOUBLE PRECISION;
BEGIN
    IF NEW.delivery_mode = 'aldi_delivery' OR NEW.delivery_mode = 'yiika_delivery' THEN
        IF NEW.shop_id IS NOT NULL THEN
            SELECT address INTO v_shop_address FROM shops WHERE id = NEW.shop_id;
        END IF;
        
        IF NEW.delivery_address IS NOT NULL THEN
            v_delivery_lat := (NEW.delivery_address->>'latitude')::DOUBLE PRECISION;
            v_delivery_lon := (NEW.delivery_address->>'longitude')::DOUBLE PRECISION;
            v_delivery_addr := NEW.delivery_address->>'address';
        END IF;
        
        INSERT INTO delivery_assignments (
            order_id, status, pickup_address, 
            delivery_latitude, delivery_longitude, delivery_address,
            delivery_fee, estimated_duration_minutes
        ) 
        SELECT NEW.id, 'pending', v_shop_address, 
               v_delivery_lat, v_delivery_lon, v_delivery_addr,
               COALESCE(NEW.delivery_fee, 500), 30
        WHERE NOT EXISTS (SELECT 1 FROM delivery_assignments WHERE order_id = NEW.id);
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ============================================
-- Realtime
-- ============================================
DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE delivery_assignments;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE delivery_tracking;
EXCEPTION WHEN OTHERS THEN NULL;
END $$;

-- ============================================
-- VÉRIFICATION FINALE
-- ============================================
SELECT 'SUCCESS: Tables créées' as result;
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('delivery_persons', 'delivery_assignments', 'delivery_tracking');
