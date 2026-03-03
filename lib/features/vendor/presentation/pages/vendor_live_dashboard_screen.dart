import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yiika_app/core/services/live_stream_service.dart';
import 'package:intl/intl.dart';

/// Dashboard des lives pour les vendeurs
class VendorLiveDashboardScreen extends StatefulWidget {
  const VendorLiveDashboardScreen({super.key});

  @override
  State<VendorLiveDashboardScreen> createState() => _VendorLiveDashboardScreenState();
}

class _VendorLiveDashboardScreenState extends State<VendorLiveDashboardScreen> {
  final _liveService = LiveStreamService();
  List<Map<String, dynamic>> _liveStreams = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLiveStreams();
  }

  Future<void> _loadLiveStreams() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    setState(() => _isLoading = true);

    final streams = await _liveService.getVendorLiveStreams(userId);

    if (mounted) {
      setState(() {
        _liveStreams = streams;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Lives'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/vendor/dashboard');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadLiveStreams,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _liveStreams.isEmpty
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadLiveStreams,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _liveStreams.length,
                    itemBuilder: (context, index) {
                      final stream = _liveStreams[index];
                      return _buildLiveCard(stream);
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/vendor/live/start');
          _loadLiveStreams();
        },
        icon: const Icon(Icons.add),
        label: const Text('Nouveau Live'),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.live_tv_outlined,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'Aucun live créé',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Créez votre premier live pour vendre en direct',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () async {
              await context.push('/vendor/live/start');
              _loadLiveStreams();
            },
            icon: const Icon(Icons.add),
            label: const Text('Créer un Live'),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveCard(Map<String, dynamic> stream) {
    final isLive = stream['is_live'] as bool? ?? false;
    final viewerCount = stream['viewer_count'] as int? ?? 0;
    final createdAt = DateTime.parse(stream['created_at']);
    final startedAt = stream['started_at'] != null
        ? DateTime.parse(stream['started_at'])
        : null;
    final endedAt = stream['ended_at'] != null
        ? DateTime.parse(stream['ended_at'])
        : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Thumbnail ou icône
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: stream['thumbnail_url'] != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            stream['thumbnail_url'],
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.video_library,
                              size: 40,
                            ),
                          ),
                        )
                      : const Icon(Icons.video_library, size: 40),
                ),
                const SizedBox(width: 16),

                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stream['title'] ?? 'Live',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        stream['description'] ?? '',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),

                      // Status badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isLive ? Colors.red : Colors.grey,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isLive ? 'EN DIRECT' : 'TERMINÉ',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(),

            // Statistiques
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStat(
                  icon: Icons.visibility,
                  label: 'Viewers',
                  value: '$viewerCount',
                ),
                if (startedAt != null)
                  _buildStat(
                    icon: Icons.play_arrow,
                    label: 'Début',
                    value: DateFormat('HH:mm').format(startedAt),
                  ),
                if (endedAt != null) ...[
                  _buildStat(
                    icon: Icons.stop,
                    label: 'Fin',
                    value: DateFormat('HH:mm').format(endedAt),
                  ),
                  _buildStat(
                    icon: Icons.timer,
                    label: 'Durée',
                    value: _formatDuration(startedAt, endedAt),
                  ),
                ],
                if (endedAt == null && !isLive)
                  _buildStat(
                    icon: Icons.access_time,
                    label: 'Créé',
                    value: DateFormat('dd/MM').format(createdAt),
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // Actions
            Row(
              children: [
                if (!isLive && endedAt == null)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        context.push('/vendor/live/start/${stream['id']}');
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Démarrer'),
                    ),
                  ),
                if (isLive)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Arrêter le live'),
                            content: const Text(
                              'Voulez-vous vraiment arrêter ce live ?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Annuler'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Arrêter'),
                              ),
                            ],
                          ),
                        );

                        if (confirm == true && mounted) {
                          await _liveService.endLiveStream(stream['id']);
                          _loadLiveStreams();
                        }
                      },
                      icon: const Icon(Icons.stop),
                      label: const Text('Arrêter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                    ),
                  ),
                if (!isLive) const SizedBox(width: 8),
                if (!isLive)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Supprimer'),
                            content: const Text(
                              'Voulez-vous vraiment supprimer ce live ?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Annuler'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(context, true),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                ),
                                child: const Text('Supprimer'),
                              ),
                            ],
                          ),
                        );

                        if (confirm == true && mounted) {
                          await _liveService.deleteLiveStream(stream['id']);
                          _loadLiveStreams();
                        }
                      },
                      icon: const Icon(Icons.delete),
                      label: const Text('Supprimer'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Column(
      children: [
        Icon(icon, size: 20, color: Colors.grey[600]),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }
  
  /// Formater la durée entre deux dates
  String _formatDuration(DateTime? start, DateTime? end) {
    if (start == null || end == null) return 'N/A';
    final duration = end.difference(start);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    
    if (hours > 0) {
      return '${hours}h${minutes.toString().padLeft(2, '0')}';
    } else if (minutes > 0) {
      return '${minutes}min${seconds > 0 ? ' ${seconds}s' : ''}';
    } else {
      return '${seconds}s';
    }
  }
}
