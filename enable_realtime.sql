-- ============================================
-- GUIDE: Activer Realtime sur les tables
-- ============================================
-- Realtime DOIT être activé via l'interface Supabase
-- Cela ne peut pas être fait avec du SQL
-- ============================================

-- ============================================
-- ÉTAPES POUR ACTIVER REALTIME
-- ============================================

/*
1. Allez sur https://supabase.com/dashboard
2. Sélectionnez votre projet YIIKA
3. Cliquez sur "Realtime" dans le menu gauche
   (Vous pouvez aussi aller dans Database > Tables > [table] > Realtime)

POUR LA TABLE: notifications
- Cliquez sur "Enable realtime" ou le toggle
- Sélectionnez les événements: INSERT, UPDATE, DELETE
- Cliquez sur "Save"

POUR LA TABLE: messages
- Cliquez sur "Enable realtime" ou le toggle
- Sélectionnez les événements: INSERT, UPDATE
- Cliquez sur "Save"

OPTIONNEL - Pour les autres tables (utiles pour les mises à jour):
- conversations: INSERT, UPDATE
- vendors: UPDATE
- product_reviews: INSERT, UPDATE, DELETE
*/

-- ============================================
-- APRÈS ACTIVATION
-- ============================================

/*
Votre application Flutter peut maintenant:

1. NOTIFICATIONS (temps réel):
   - Recevoir les notifications dès qu'elles sont créées
   - Marquer comme lues en temps réel
   - Supprimer avec synchronisation instantanée

2. MESSAGES (temps réel):
   - Recevoir les messages immédiatement
   - Voir le statut "lu" en temps réel
   - Synchronisation instantanée entre les deux participants

3. CONVERSATIONS:
   - Mettre à jour le dernier message en temps réel
   - Voir la liste des conversations se rafraîchir

4. VENDORS & REVIEWS:
   - Mises à jour instantanées des approuvements
   - Nouvelles évaluations visibles immédiatement
*/

-- ============================================
-- VÉRIFICATION APRÈS ACTIVATION
-- ============================================

/*
Pour vérifier que Realtime est activé:

1. Allez dans Realtime > Subscriptions
2. Vous devriez voir les tables: notifications, messages

Ou dans l'interface du dashboard:
- Database > Tables > [table name]
- Vous devriez voir "Realtime enabled" en vert
*/

-- ============================================
-- RÉSUMÉ FINAL
-- ============================================

/*
✅ Étapes complétées:
  1. Tables de base créées (supabase_setup.sql)
  2. Admin super user créé (create_super_admin.sql)
  3. Nouvelles tables créées (new_features_setup.sql)
  4. Buckets Storage créés (vendor-documents, products)
  5. 👉 Realtime à activer sur notifications et messages

Après cette dernière étape, votre backend Supabase sera COMPLÈTEMENT PRÊT ! 🚀
*/
