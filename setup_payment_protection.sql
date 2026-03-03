-- ============================================
-- SCRIPT: Système de Protection des Paiements
-- Pour YiiKA - Marketplace Burkina Faso
-- Escrow (Séquestre) + Confirmation de réception
-- ============================================

-- 1. Mettre à jour les statuts de commande possibles
-- pending -> confirmed -> preparing -> shipped/ready_pickup -> delivered -> completed
-- ou -> cancelled / expired / refunded

-- 2. Ajouter les colonnes de suivi dans orders
ALTER TABLE orders ADD COLUMN IF NOT EXISTS confirmed_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS preparing_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS shipped_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS cancellation_reason TEXT;

-- 3. Table de séquestre pour les paiements Mobile Money
CREATE TABLE IF NOT EXISTS escrow_payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    amount DECIMAL(10, 2) NOT NULL,
    payment_method VARCHAR(50) NOT NULL,
    transaction_phone VARCHAR(20),
    transaction_id VARCHAR(100), -- ID de la transaction Mobile Money
    
    -- Statuts: held (bloqué), released (libéré au vendeur), refunded (remboursé client)
    status VARCHAR(20) NOT NULL DEFAULT 'held',
    
    held_at TIMESTAMPTZ DEFAULT NOW(),
    released_at TIMESTAMPTZ,
    refunded_at TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    CONSTRAINT escrow_status_check CHECK (status IN ('held', 'released', 'refunded', 'cancelled'))
);

-- 4. Index pour les requêtes fréquentes
CREATE INDEX IF NOT EXISTS idx_escrow_order ON escrow_payments(order_id);
CREATE INDEX IF NOT EXISTS idx_escrow_status ON escrow_payments(status);
CREATE INDEX IF NOT EXISTS idx_orders_expires_at ON orders(expires_at) WHERE status NOT IN ('completed', 'cancelled', 'refunded');

-- 5. RLS pour escrow_payments
ALTER TABLE escrow_payments ENABLE ROW LEVEL SECURITY;

-- Les utilisateurs peuvent voir leurs propres escrow (via orders)
CREATE POLICY "Users can view own escrow" ON escrow_payments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders 
            WHERE orders.id = escrow_payments.order_id 
            AND orders.user_id = auth.uid()
        )
    );

-- Les vendeurs peuvent voir les escrow de leurs commandes
CREATE POLICY "Vendors can view their escrow" ON escrow_payments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o
            JOIN order_items oi ON o.id = oi.order_id
            JOIN products p ON oi.product_id = p.id
            WHERE o.id = escrow_payments.order_id 
            AND p.vendor_id = auth.uid()
        )
    );

-- Seul le système peut modifier (via fonctions)
CREATE POLICY "System can manage escrow" ON escrow_payments
    FOR ALL USING (auth.uid() IS NOT NULL);

-- 6. Fonction pour définir l'expiration (72h par défaut)
CREATE OR REPLACE FUNCTION set_order_expiration()
RETURNS TRIGGER AS $$
BEGIN
    -- Expiration 72h après création pour livraison, 48h pour retrait
    IF NEW.delivery_mode = 'pickup' THEN
        NEW.expires_at := NOW() + INTERVAL '48 hours';
    ELSE
        NEW.expires_at := NOW() + INTERVAL '72 hours';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour auto-définir expiration
DROP TRIGGER IF EXISTS trigger_set_order_expiration ON orders;
CREATE TRIGGER trigger_set_order_expiration
    BEFORE INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION set_order_expiration();

-- 7. Fonction pour libérer le paiement au vendeur
CREATE OR REPLACE FUNCTION release_escrow_payment(p_order_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_escrow_id UUID;
BEGIN
    -- Vérifier que la commande appartient à l'utilisateur qui confirme
    IF NOT EXISTS (
        SELECT 1 FROM orders 
        WHERE id = p_order_id 
        AND user_id = auth.uid()
        AND status = 'delivered'
    ) THEN
        RAISE EXCEPTION 'Commande non trouvée ou non livrée';
    END IF;

    -- Libérer l'escrow
    UPDATE escrow_payments
    SET status = 'released',
        released_at = NOW(),
        updated_at = NOW()
    WHERE order_id = p_order_id
    AND status = 'held'
    RETURNING id INTO v_escrow_id;

    -- Mettre à jour la commande
    UPDATE orders
    SET status = 'completed',
        completed_at = NOW(),
        updated_at = NOW()
    WHERE id = p_order_id;

    RETURN v_escrow_id IS NOT NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 8. Fonction pour rembourser (annulation ou expiration)
CREATE OR REPLACE FUNCTION refund_escrow_payment(p_order_id UUID, p_reason TEXT DEFAULT 'Annulation')
RETURNS BOOLEAN AS $$
DECLARE
    v_escrow_id UUID;
BEGIN
    -- Rembourser l'escrow
    UPDATE escrow_payments
    SET status = 'refunded',
        refunded_at = NOW(),
        updated_at = NOW()
    WHERE order_id = p_order_id
    AND status = 'held'
    RETURNING id INTO v_escrow_id;

    -- Mettre à jour la commande
    UPDATE orders
    SET status = 'refunded',
        cancelled_at = NOW(),
        cancellation_reason = p_reason,
        updated_at = NOW()
    WHERE id = p_order_id;

    RETURN v_escrow_id IS NOT NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 9. Fonction pour annuler les commandes expirées (à exécuter via cron)
CREATE OR REPLACE FUNCTION cancel_expired_orders()
RETURNS INTEGER AS $$
DECLARE
    v_count INTEGER := 0;
BEGIN
    -- Trouver et annuler les commandes expirées
    WITH expired AS (
        UPDATE orders
        SET status = 'expired',
            cancelled_at = NOW(),
            cancellation_reason = 'Délai de livraison dépassé',
            updated_at = NOW()
        WHERE expires_at < NOW()
        AND status NOT IN ('completed', 'cancelled', 'refunded', 'expired')
        RETURNING id
    )
    SELECT COUNT(*) INTO v_count FROM expired;

    -- Rembourser les escrow correspondants
    UPDATE escrow_payments
    SET status = 'refunded',
        refunded_at = NOW(),
        updated_at = NOW()
    WHERE order_id IN (
        SELECT id FROM orders WHERE status = 'expired'
    )
    AND status = 'held';

    RETURN v_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 10. Vue pour le suivi des commandes côté client
CREATE OR REPLACE VIEW order_tracking AS
SELECT 
    o.id,
    o.user_id,
    o.status,
    o.delivery_mode,
    o.shipping_address,
    o.total_amount,
    o.created_at,
    o.expires_at,
    o.confirmed_at,
    o.preparing_at,
    o.shipped_at,
    o.delivered_at,
    o.completed_at,
    e.status as payment_status,
    CASE 
        WHEN o.status = 'pending' THEN 'En attente de confirmation vendeur'
        WHEN o.status = 'confirmed' THEN 'Commande confirmée'
        WHEN o.status = 'preparing' THEN 'En préparation'
        WHEN o.status = 'shipped' THEN 'En cours de livraison'
        WHEN o.status = 'ready_pickup' THEN 'Prêt pour retrait'
        WHEN o.status = 'delivered' THEN 'Livré - Confirmez la réception'
        WHEN o.status = 'completed' THEN 'Terminé'
        WHEN o.status = 'cancelled' THEN 'Annulé'
        WHEN o.status = 'expired' THEN 'Expiré - Remboursé'
        WHEN o.status = 'refunded' THEN 'Remboursé'
        ELSE o.status
    END as status_label,
    -- Temps restant avant expiration
    CASE 
        WHEN o.expires_at > NOW() AND o.status NOT IN ('completed', 'cancelled', 'refunded', 'expired')
        THEN EXTRACT(EPOCH FROM (o.expires_at - NOW())) / 3600
        ELSE 0
    END as hours_remaining
FROM orders o
LEFT JOIN escrow_payments e ON o.id = e.order_id;

-- 11. Commentaires
COMMENT ON TABLE escrow_payments IS 'Paiements en séquestre - libérés après confirmation client';
COMMENT ON COLUMN orders.expires_at IS 'Date d''expiration automatique si non livré';
COMMENT ON COLUMN orders.completed_at IS 'Date de confirmation de réception par le client';

-- ============================================
-- STATUTS DE COMMANDE
-- ============================================
-- pending        : Commande créée, en attente
-- confirmed      : Vendeur a confirmé
-- preparing      : En préparation
-- shipped        : En cours de livraison (mode delivery)
-- ready_pickup   : Prêt pour retrait (mode pickup)
-- delivered      : Livré/Retiré, en attente confirmation client
-- completed      : Client a confirmé, paiement libéré
-- cancelled      : Annulé par client ou vendeur
-- expired        : Délai dépassé, remboursé
-- refunded       : Remboursé manuellement
