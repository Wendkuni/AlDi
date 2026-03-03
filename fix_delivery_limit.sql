-- =====================================================
-- FIX: Supprimer la limite de livraisons simultanées
-- =====================================================
-- Ce script supprime le trigger qui limite le nombre
-- de livraisons qu'un livreur peut accepter
-- =====================================================

-- 1. Supprimer le trigger qui bloque
DROP TRIGGER IF EXISTS check_delivery_limit_trigger ON public.delivery_assignments;

-- 2. Optionnel: Supprimer la fonction associée
DROP FUNCTION IF EXISTS check_delivery_limit();

-- 3. Alternative: Si vous voulez garder une limite mais plus élevée,
--    mettez à jour la colonne max_concurrent_deliveries dans delivery_persons
--    Par défaut, on met une limite très haute (100)
UPDATE public.delivery_persons 
SET max_concurrent_deliveries = 100 
WHERE max_concurrent_deliveries IS NULL OR max_concurrent_deliveries < 100;

-- 4. Vérification que le trigger est bien supprimé
SELECT 
    trigger_name,
    event_manipulation,
    action_statement
FROM information_schema.triggers 
WHERE trigger_name = 'check_delivery_limit_trigger';

-- Si la requête ci-dessus retourne 0 lignes, le trigger est bien supprimé

SELECT 'Limite de livraisons simultanées supprimée avec succès!' AS status;
