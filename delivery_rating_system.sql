-- =====================================================
-- Script: Système de notation des livreurs (style Bolt Food)
-- =====================================================

-- 1. Table pour stocker les avis sur les livreurs
CREATE TABLE IF NOT EXISTS delivery_reviews (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  delivery_person_id UUID REFERENCES delivery_persons(id) ON DELETE CASCADE,
  customer_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  tags TEXT[] DEFAULT '{}',
  created_at TIMESTAMPTZ DEFAULT NOW(),
  
  -- Un client ne peut noter qu'une fois par commande
  UNIQUE(order_id, customer_id)
);

-- 2. Index pour les performances
CREATE INDEX IF NOT EXISTS idx_delivery_reviews_delivery_person 
  ON delivery_reviews(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_delivery_reviews_customer 
  ON delivery_reviews(customer_id);
CREATE INDEX IF NOT EXISTS idx_delivery_reviews_created 
  ON delivery_reviews(created_at DESC);

-- 3. Ajouter colonne review_count à delivery_persons si elle n'existe pas
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns 
    WHERE table_name = 'delivery_persons' AND column_name = 'review_count'
  ) THEN
    ALTER TABLE delivery_persons ADD COLUMN review_count INTEGER DEFAULT 0;
  END IF;
END $$;

-- 4. Activer RLS sur la table delivery_reviews
ALTER TABLE delivery_reviews ENABLE ROW LEVEL SECURITY;

-- 5. Politiques RLS pour delivery_reviews

-- Les clients peuvent voir leurs propres avis
CREATE POLICY "customers_view_own_reviews" ON delivery_reviews
  FOR SELECT
  USING (auth.uid() = customer_id);

-- Les livreurs peuvent voir leurs avis (anonymisés ou non)
CREATE POLICY "delivery_persons_view_reviews" ON delivery_reviews
  FOR SELECT
  USING (
    delivery_person_id IN (
      SELECT id FROM delivery_persons WHERE user_id = auth.uid()
    )
  );

-- Les clients peuvent créer des avis pour leurs commandes
CREATE POLICY "customers_create_reviews" ON delivery_reviews
  FOR INSERT
  WITH CHECK (
    auth.uid() = customer_id
    AND EXISTS (
      SELECT 1 FROM orders 
      WHERE orders.id = order_id 
      AND orders.customer_id = auth.uid()
      AND orders.status = 'delivered'
    )
  );

-- 6. Fonction pour obtenir les statistiques d'un livreur
CREATE OR REPLACE FUNCTION get_delivery_person_stats(p_delivery_person_id UUID)
RETURNS JSON AS $$
DECLARE
  result JSON;
BEGIN
  SELECT json_build_object(
    'average_rating', COALESCE(AVG(rating)::NUMERIC(2,1), 0),
    'total_reviews', COUNT(*),
    'rating_distribution', json_build_object(
      '5', COUNT(*) FILTER (WHERE rating = 5),
      '4', COUNT(*) FILTER (WHERE rating = 4),
      '3', COUNT(*) FILTER (WHERE rating = 3),
      '2', COUNT(*) FILTER (WHERE rating = 2),
      '1', COUNT(*) FILTER (WHERE rating = 1)
    ),
    'common_tags', (
      SELECT json_agg(tag_count.tag)
      FROM (
        SELECT unnest(tags) as tag, COUNT(*) as cnt
        FROM delivery_reviews
        WHERE delivery_person_id = p_delivery_person_id
        GROUP BY tag
        ORDER BY cnt DESC
        LIMIT 5
      ) tag_count
    ),
    'recent_reviews', (
      SELECT json_agg(review_data)
      FROM (
        SELECT 
          id,
          rating,
          comment,
          tags,
          created_at,
          (SELECT full_name FROM users WHERE id = customer_id) as customer_name
        FROM delivery_reviews
        WHERE delivery_person_id = p_delivery_person_id
        ORDER BY created_at DESC
        LIMIT 10
      ) review_data
    )
  ) INTO result
  FROM delivery_reviews
  WHERE delivery_person_id = p_delivery_person_id;

  RETURN COALESCE(result, '{"average_rating": 0, "total_reviews": 0}'::JSON);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 7. Trigger pour mettre à jour automatiquement la note moyenne du livreur
CREATE OR REPLACE FUNCTION update_delivery_person_rating()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE delivery_persons
  SET 
    rating = (
      SELECT COALESCE(AVG(rating)::NUMERIC(2,1), 0)
      FROM delivery_reviews
      WHERE delivery_person_id = NEW.delivery_person_id
    ),
    review_count = (
      SELECT COUNT(*)
      FROM delivery_reviews
      WHERE delivery_person_id = NEW.delivery_person_id
    )
  WHERE id = NEW.delivery_person_id;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Créer le trigger
DROP TRIGGER IF EXISTS trigger_update_delivery_rating ON delivery_reviews;
CREATE TRIGGER trigger_update_delivery_rating
  AFTER INSERT OR UPDATE ON delivery_reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_delivery_person_rating();

-- 8. Fonction RPC pour soumettre un avis (avec validation)
CREATE OR REPLACE FUNCTION submit_delivery_review(
  p_order_id UUID,
  p_delivery_person_id UUID,
  p_rating INTEGER,
  p_comment TEXT DEFAULT NULL,
  p_tags TEXT[] DEFAULT '{}'
)
RETURNS JSON AS $$
DECLARE
  v_user_id UUID;
  v_order RECORD;
  v_review_id UUID;
BEGIN
  v_user_id := auth.uid();
  
  -- Vérifier que l'utilisateur est connecté
  IF v_user_id IS NULL THEN
    RETURN json_build_object('success', false, 'error', 'Non authentifié');
  END IF;
  
  -- Vérifier que la commande existe et appartient à l'utilisateur
  SELECT id, status INTO v_order
  FROM orders
  WHERE id = p_order_id AND customer_id = v_user_id;
  
  IF NOT FOUND THEN
    RETURN json_build_object('success', false, 'error', 'Commande non trouvée');
  END IF;
  
  -- Vérifier que la commande est bien livrée
  IF v_order.status != 'delivered' THEN
    RETURN json_build_object('success', false, 'error', 'La commande n''est pas encore livrée');
  END IF;
  
  -- Vérifier que l'avis n'existe pas déjà
  IF EXISTS (
    SELECT 1 FROM delivery_reviews 
    WHERE order_id = p_order_id AND customer_id = v_user_id
  ) THEN
    RETURN json_build_object('success', false, 'error', 'Vous avez déjà noté cette livraison');
  END IF;
  
  -- Insérer l'avis
  INSERT INTO delivery_reviews (
    order_id, 
    delivery_person_id, 
    customer_id, 
    rating, 
    comment, 
    tags
  )
  VALUES (
    p_order_id,
    p_delivery_person_id,
    v_user_id,
    p_rating,
    p_comment,
    p_tags
  )
  RETURNING id INTO v_review_id;
  
  RETURN json_build_object(
    'success', true, 
    'review_id', v_review_id,
    'message', 'Merci pour votre avis !'
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 9. Fonction pour vérifier si un client peut noter une commande
CREATE OR REPLACE FUNCTION can_rate_delivery(p_order_id UUID)
RETURNS JSON AS $$
DECLARE
  v_user_id UUID;
  v_order RECORD;
  v_delivery_person RECORD;
BEGIN
  v_user_id := auth.uid();
  
  IF v_user_id IS NULL THEN
    RETURN json_build_object('can_rate', false, 'reason', 'Non authentifié');
  END IF;
  
  -- Récupérer la commande
  SELECT o.*, dp.id as dp_id, dp.user_id as dp_user_id, u.full_name as dp_name, u.photo_url as dp_photo
  INTO v_order
  FROM orders o
  LEFT JOIN delivery_persons dp ON o.delivery_person_id = dp.id
  LEFT JOIN users u ON dp.user_id = u.id
  WHERE o.id = p_order_id AND o.customer_id = v_user_id;
  
  IF NOT FOUND THEN
    RETURN json_build_object('can_rate', false, 'reason', 'Commande non trouvée');
  END IF;
  
  IF v_order.status != 'delivered' THEN
    RETURN json_build_object('can_rate', false, 'reason', 'Commande non livrée');
  END IF;
  
  IF v_order.dp_id IS NULL THEN
    RETURN json_build_object('can_rate', false, 'reason', 'Pas de livreur assigné');
  END IF;
  
  -- Vérifier si déjà noté
  IF EXISTS (
    SELECT 1 FROM delivery_reviews 
    WHERE order_id = p_order_id AND customer_id = v_user_id
  ) THEN
    RETURN json_build_object('can_rate', false, 'reason', 'Déjà noté');
  END IF;
  
  RETURN json_build_object(
    'can_rate', true,
    'delivery_person_id', v_order.dp_id,
    'delivery_person_name', v_order.dp_name,
    'delivery_person_photo', v_order.dp_photo
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 10. Accorder les permissions
GRANT EXECUTE ON FUNCTION get_delivery_person_stats(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION submit_delivery_review(UUID, UUID, INTEGER, TEXT, TEXT[]) TO authenticated;
GRANT EXECUTE ON FUNCTION can_rate_delivery(UUID) TO authenticated;

SELECT 'Système de notation des livreurs installé avec succès !' as status;
