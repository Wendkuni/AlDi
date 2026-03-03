-- ============================================
-- SCRIPT: Système de Vérification Sécurisée des Livraisons
-- Pour YiiKA - Marketplace Burkina Faso
-- GPS + QR Code + Photo + Timer automatique
-- ============================================

-- 1. Ajouter les colonnes pour le QR code pickup
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_verification_code VARCHAR(50);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_code_generated_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_verified_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_verified_by UUID REFERENCES users(id);

-- 2. Ajouter les colonnes pour la vérification GPS de livraison
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_verified_lat DECIMAL(10, 8);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_verified_lng DECIMAL(11, 8);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_distance_meters INTEGER;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_proof_photo TEXT; -- URL de la photo

-- 3. Ajouter colonnes pour le timer de confirmation
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS confirmation_reminder_sent_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS auto_confirmed_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS confirmation_deadline TIMESTAMPTZ;

-- 4. Index pour les recherches
CREATE INDEX IF NOT EXISTS idx_orders_pickup_code ON orders(pickup_verification_code) WHERE pickup_verification_code IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_orders_confirmation_deadline ON orders(confirmation_deadline) WHERE status = 'delivered';

-- 5. Fonction pour définir le délai de confirmation après livraison
CREATE OR REPLACE FUNCTION set_confirmation_deadline()
RETURNS TRIGGER AS $$
BEGIN
    -- Quand le statut passe à 'delivered', définir le deadline de confirmation (72h)
    IF NEW.status = 'delivered' AND OLD.status != 'delivered' THEN
        NEW.confirmation_deadline := NOW() + INTERVAL '72 hours';
        NEW.delivered_at := COALESCE(NEW.delivered_at, NOW());
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger
DROP TRIGGER IF EXISTS trigger_set_confirmation_deadline ON orders;
CREATE TRIGGER trigger_set_confirmation_deadline
    BEFORE UPDATE ON orders
    FOR EACH ROW
    EXECUTE FUNCTION set_confirmation_deadline();

-- 6. Fonction pour vérifier le code QR de pickup (appelée par l'app)
CREATE OR REPLACE FUNCTION verify_pickup_code(
    p_order_id UUID,
    p_verification_code VARCHAR(50),
    p_vendor_id UUID
)
RETURNS JSONB AS $$
DECLARE
    v_order RECORD;
BEGIN
    -- Récupérer la commande
    SELECT * INTO v_order FROM orders WHERE id = p_order_id;
    
    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'Commande non trouvée');
    END IF;
    
    -- Vérifier le statut
    IF v_order.status != 'ready_pickup' THEN
        RETURN jsonb_build_object(
            'success', false, 
            'error', 'Commande non prête pour le retrait (statut: ' || v_order.status || ')'
        );
    END IF;
    
    -- Vérifier le code
    IF v_order.pickup_verification_code IS NULL OR v_order.pickup_verification_code != p_verification_code THEN
        RETURN jsonb_build_object('success', false, 'error', 'Code de vérification invalide');
    END IF;
    
    -- Tout est bon, mettre à jour
    UPDATE orders SET
        status = 'delivered',
        delivered_at = NOW(),
        pickup_verified_at = NOW(),
        pickup_verified_by = p_vendor_id,
        confirmation_deadline = NOW() + INTERVAL '72 hours',
        updated_at = NOW()
    WHERE id = p_order_id;
    
    RETURN jsonb_build_object(
        'success', true, 
        'message', 'Retrait confirmé ! En attente de confirmation client.'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 7. Fonction pour marquer livré avec vérification GPS
CREATE OR REPLACE FUNCTION mark_delivered_with_gps(
    p_order_id UUID,
    p_deliverer_lat DECIMAL(10, 8),
    p_deliverer_lng DECIMAL(11, 8),
    p_photo_url TEXT DEFAULT NULL
)
RETURNS JSONB AS $$
DECLARE
    v_order RECORD;
    v_client_lat DECIMAL(10, 8);
    v_client_lng DECIMAL(11, 8);
    v_distance_meters INTEGER;
    v_max_distance INTEGER := 100; -- 100 mètres max
BEGIN
    -- Récupérer la commande avec l'adresse de livraison
    SELECT o.*, 
           COALESCE(o.delivery_lat, u.latitude) as client_lat,
           COALESCE(o.delivery_lng, u.longitude) as client_lng
    INTO v_order 
    FROM orders o
    LEFT JOIN users u ON o.user_id = u.id
    WHERE o.id = p_order_id;
    
    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'Commande non trouvée');
    END IF;
    
    -- Vérifier le statut
    IF v_order.status NOT IN ('shipped', 'ready_pickup') THEN
        RETURN jsonb_build_object(
            'success', false, 
            'error', 'Commande non en cours de livraison (statut: ' || v_order.status || ')'
        );
    END IF;
    
    -- Récupérer les coordonnées du client
    v_client_lat := v_order.client_lat;
    v_client_lng := v_order.client_lng;
    
    IF v_client_lat IS NULL OR v_client_lng IS NULL THEN
        -- Pas de coordonnées client, on autorise quand même mais on log
        v_distance_meters := -1; -- Indique pas de vérification possible
    ELSE
        -- Calculer la distance (formule Haversine simplifiée)
        v_distance_meters := (
            6371000 * acos(
                cos(radians(p_deliverer_lat)) * cos(radians(v_client_lat)) *
                cos(radians(v_client_lng) - radians(p_deliverer_lng)) +
                sin(radians(p_deliverer_lat)) * sin(radians(v_client_lat))
            )
        )::INTEGER;
        
        -- Vérifier la distance
        IF v_distance_meters > v_max_distance THEN
            RETURN jsonb_build_object(
                'success', false, 
                'error', 'Vous êtes à ' || v_distance_meters || 'm du client. Rapprochez-vous à moins de ' || v_max_distance || 'm.',
                'distance', v_distance_meters,
                'maxDistance', v_max_distance
            );
        END IF;
    END IF;
    
    -- Tout est bon, mettre à jour
    UPDATE orders SET
        status = 'delivered',
        delivered_at = NOW(),
        delivery_verified_lat = p_deliverer_lat,
        delivery_verified_lng = p_deliverer_lng,
        delivery_distance_meters = v_distance_meters,
        delivery_proof_photo = p_photo_url,
        confirmation_deadline = NOW() + INTERVAL '72 hours',
        updated_at = NOW()
    WHERE id = p_order_id;
    
    RETURN jsonb_build_object(
        'success', true, 
        'message', 'Livraison confirmée !',
        'distance', v_distance_meters
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 8. Fonction pour envoyer les rappels de confirmation (à exécuter via cron toutes les heures)
CREATE OR REPLACE FUNCTION send_confirmation_reminders()
RETURNS TABLE(order_id UUID, hours_elapsed INTEGER, action_taken TEXT) AS $$
DECLARE
    v_order RECORD;
BEGIN
    -- Parcourir les commandes livrées mais non confirmées
    FOR v_order IN 
        SELECT o.id, o.user_id, o.delivered_at, o.confirmation_reminder_sent_at
        FROM orders o
        WHERE o.status = 'delivered'
        AND o.delivered_at IS NOT NULL
        AND o.confirmation_deadline > NOW()
    LOOP
        -- Calculer les heures écoulées
        hours_elapsed := EXTRACT(EPOCH FROM (NOW() - v_order.delivered_at)) / 3600;
        order_id := v_order.id;
        
        -- Rappel à 48h si pas encore envoyé
        IF hours_elapsed >= 48 AND hours_elapsed < 72 AND v_order.confirmation_reminder_sent_at IS NULL THEN
            -- Créer une notification de rappel
            INSERT INTO notifications (user_id, title, body, type, data, created_at)
            VALUES (
                v_order.user_id,
                '📦 Confirmez votre commande',
                'Vous avez reçu votre commande ? Confirmez la réception pour finaliser.',
                'order_reminder',
                jsonb_build_object('orderId', v_order.id, 'hoursElapsed', hours_elapsed),
                NOW()
            );
            
            -- Marquer le rappel comme envoyé
            UPDATE orders SET confirmation_reminder_sent_at = NOW() WHERE id = v_order.id;
            
            action_taken := 'reminder_sent_48h';
            RETURN NEXT;
        END IF;
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 9. Fonction pour auto-confirmer les commandes après 72h (à exécuter via cron)
CREATE OR REPLACE FUNCTION auto_confirm_expired_deliveries()
RETURNS TABLE(order_id UUID, auto_confirmed BOOLEAN) AS $$
DECLARE
    v_order RECORD;
BEGIN
    FOR v_order IN 
        SELECT o.id, o.user_id
        FROM orders o
        WHERE o.status = 'delivered'
        AND o.confirmation_deadline IS NOT NULL
        AND o.confirmation_deadline < NOW()
    LOOP
        order_id := v_order.id;
        
        BEGIN
            -- Libérer l'escrow
            UPDATE escrow_payments
            SET status = 'released',
                released_at = NOW(),
                updated_at = NOW()
            WHERE order_id = v_order.id
            AND status = 'held';
            
            -- Mettre à jour la commande
            UPDATE orders SET
                status = 'completed',
                completed_at = NOW(),
                auto_confirmed_at = NOW(),
                updated_at = NOW()
            WHERE id = v_order.id;
            
            -- Notifier le client
            INSERT INTO notifications (user_id, title, body, type, data, created_at)
            VALUES (
                v_order.user_id,
                '✅ Commande auto-confirmée',
                'Votre commande a été automatiquement confirmée après 72h. Le paiement a été libéré au vendeur.',
                'order_auto_confirmed',
                jsonb_build_object('orderId', v_order.id),
                NOW()
            );
            
            auto_confirmed := true;
            RETURN NEXT;
        EXCEPTION WHEN OTHERS THEN
            auto_confirmed := false;
            RETURN NEXT;
        END;
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 10. Fonction pour contester une auto-confirmation (dans les 7 jours)
CREATE OR REPLACE FUNCTION dispute_order(
    p_order_id UUID,
    p_reason TEXT,
    p_user_id UUID
)
RETURNS JSONB AS $$
DECLARE
    v_order RECORD;
BEGIN
    SELECT * INTO v_order FROM orders WHERE id = p_order_id AND user_id = p_user_id;
    
    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'error', 'Commande non trouvée');
    END IF;
    
    -- Vérifier si la contestation est encore possible (7 jours après auto-confirmation)
    IF v_order.auto_confirmed_at IS NOT NULL THEN
        IF NOW() > v_order.auto_confirmed_at + INTERVAL '7 days' THEN
            RETURN jsonb_build_object(
                'success', false, 
                'error', 'Le délai de contestation (7 jours) est dépassé'
            );
        END IF;
    END IF;
    
    -- Créer une entrée de contestation
    INSERT INTO order_disputes (order_id, user_id, reason, status, created_at)
    VALUES (p_order_id, p_user_id, p_reason, 'pending', NOW());
    
    -- Mettre à jour le statut de la commande
    UPDATE orders SET
        status = 'disputed',
        updated_at = NOW()
    WHERE id = p_order_id;
    
    RETURN jsonb_build_object(
        'success', true, 
        'message', 'Contestation enregistrée. Notre équipe vous contactera sous 48h.'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 11. Table pour les contestations
CREATE TABLE IF NOT EXISTS order_disputes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    reason TEXT NOT NULL,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'investigating', 'resolved', 'rejected')),
    resolution TEXT,
    resolved_by UUID REFERENCES users(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    resolved_at TIMESTAMPTZ
);

-- 12. Ajouter 'disputed' aux statuts possibles
ALTER TABLE orders DROP CONSTRAINT IF EXISTS order_status_check;
ALTER TABLE orders ADD CONSTRAINT order_status_check CHECK (
  status IN (
    'pending', 'confirmed', 'preparing', 'ready_pickup', 'shipped', 
    'delivered', 'completed', 'cancelled', 'expired', 'refunded', 'disputed'
  )
);

-- 13. RLS pour order_disputes
ALTER TABLE order_disputes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own disputes" ON order_disputes
    FOR SELECT USING (user_id = auth.uid());

CREATE POLICY "Users can create disputes" ON order_disputes
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- 14. Commentaires
COMMENT ON COLUMN orders.pickup_verification_code IS 'Code QR unique pour le retrait en boutique';
COMMENT ON COLUMN orders.delivery_verified_lat IS 'Latitude GPS du livreur lors de la confirmation';
COMMENT ON COLUMN orders.delivery_distance_meters IS 'Distance en mètres entre le livreur et le client lors de la confirmation';
COMMENT ON COLUMN orders.confirmation_deadline IS 'Date limite pour confirmer (auto-confirm après)';
COMMENT ON COLUMN orders.auto_confirmed_at IS 'Date de confirmation automatique (si applicable)';
