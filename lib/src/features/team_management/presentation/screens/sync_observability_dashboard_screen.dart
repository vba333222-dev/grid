import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:grid_app/src/core/sync/observability/field_validation_instrumentation.dart';
import 'package:grid_app/src/core/sync/orchestration/sync_replay_orchestrator.dart';
import 'package:grid_app/src/core/sync/sync_engine.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/features/team_management/presentation/providers/sync_observability_providers.dart';

class SyncObservabilityDashboardScreen extends ConsumerStatefulWidget {
  const SyncObservabilityDashboardScreen({super.key});

  @override
  ConsumerState<SyncObservabilityDashboardScreen> createState() => _SyncObservabilityDashboardScreenState();
}

class _SyncObservabilityDashboardScreenState extends ConsumerState<SyncObservabilityDashboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatTimestamp(int? ms) {
    if (ms == null || ms == 0) return 'N/A';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
           '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Sync Observability Dashboard'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: theme.colorScheme.primary,
          labelColor: theme.colorScheme.primary,
          unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
          tabs: const [
            Tab(icon: Icon(Icons.dashboard_customize_outlined), text: 'Overview'),
            Tab(icon: Icon(Icons.health_and_safety_outlined), text: 'Field Health & Beta'),
            Tab(icon: Icon(Icons.queue_outlined), text: 'Active Queue'),
            Tab(icon: Icon(Icons.announcement_outlined), text: 'Dead Letters'),
            Tab(icon: Icon(Icons.analytics_outlined), text: 'Telemetry Logs'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh All Data',
            onPressed: () {
              HapticFeedback.lightImpact();
              ref.invalidate(syncObservabilityDiagnosticsProvider);
              ref.invalidate(syncQueueItemsProvider);
              ref.invalidate(syncDeadLettersProvider);
              ref.invalidate(syncTelemetryLogsProvider);
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(context, theme),
          _buildFieldHealthTab(context, theme),
          _buildQueueTab(context, theme),
          _buildDeadLetterTab(context, theme),
          _buildTelemetryTab(context, theme),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context, ThemeData theme) {
    final diagnosticsAsync = ref.watch(syncObservabilityDiagnosticsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        ref.invalidate(syncObservabilityDiagnosticsProvider);
        ref.invalidate(syncQueueItemsProvider);
        ref.invalidate(syncDeadLettersProvider);
        ref.invalidate(syncTelemetryLogsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // System Degraded Banner
          Consumer(
            builder: (context, ref, child) {
              final inst = ref.watch(fieldValidationInstrumentationProvider);
              final isDegraded = inst.isSystemDegraded;
              if (!isDegraded) {
                return Card(
                  color: AppTheme.success.withAlpha(25),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: AppTheme.success.withAlpha(100)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppTheme.success),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('System Status: Optimal', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.success)),
                              const SizedBox(height: 4),
                              Text('Thermal pressure and memory levels are within normal operating parameters.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Card(
                color: AppTheme.appError.withAlpha(25),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: AppTheme.appError.withAlpha(100)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: AppTheme.appError),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              'System Status: DEGRADED', 
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.appError),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              inst.resetDegradationState();
                              ref.invalidate(syncObservabilityDiagnosticsProvider);
                              setState(() {});
                            },
                            icon: const Icon(Icons.restore, size: 16),
                            label: const Text('Reset'),
                            style: TextButton.styleFrom(foregroundColor: AppTheme.appError),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Operating under protective degradation constraints. '
                        'Thermal Throttling: ${inst.isThermalThrottling ? "YES" : "NO"} | '
                        'Low Memory: ${inst.isLowMemory ? "YES" : "NO"}',
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),

          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Administrative Controls',
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Manage sync engine lifecycle, prune telemetry, and manually recover circuit breakers.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          final engine = await ref.read(syncEngineProvider.future);
                          engine.resetCircuitBreaker();
                          ref.invalidate(syncObservabilityDiagnosticsProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Circuit breaker manually reset.')),
                            );
                          }
                        },
                        icon: const Icon(Icons.restore),
                        label: const Text('Reset Breaker'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.warning,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          final count = await ref.read(syncReplayOrchestratorProvider).retryAllDeadLetters();
                          ref.invalidate(syncDeadLettersProvider);
                          ref.invalidate(syncQueueItemsProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Retried $count dead letter(s).')),
                            );
                          }
                        },
                        icon: const Icon(Icons.replay_circle_filled),
                        label: const Text('Retry All DLQ'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.success,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await ref.read(fieldValidationInstrumentationProvider).pruneTelemetry();
                          ref.invalidate(syncTelemetryLogsProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Telemetry pruned to max 1000 records.')),
                            );
                          }
                        },
                        icon: const Icon(Icons.auto_delete_outlined),
                        label: const Text('Prune Telemetry'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          HapticFeedback.mediumImpact();
                          await ref.read(syncReplayOrchestratorProvider).clearTelemetry();
                          ref.invalidate(syncTelemetryLogsProvider);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('All telemetry logs cleared.')),
                            );
                          }
                        },
                        icon: const Icon(Icons.cleaning_services_outlined, color: AppTheme.appError),
                        label: const Text('Clear Telemetry', style: TextStyle(color: AppTheme.appError)),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppTheme.appError)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          final inst = ref.read(fieldValidationInstrumentationProvider);
                          inst.simulateSystemDegradation(thermal: true, memory: true);
                          setState(() {});
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Simulating System Degraded state (Thermal & Memory).')),
                            );
                          }
                        },
                        icon: const Icon(Icons.warning_amber_outlined, color: AppTheme.warning),
                        label: const Text('Simulate Degraded', style: TextStyle(color: AppTheme.warning)),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppTheme.warning)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          Text(
            'Replay Ownership & Mutex Diagnostics',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          diagnosticsAsync.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
            error: (err, stack) => Card(
              color: AppTheme.appError.withAlpha(25),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text('Failed to load diagnostics: $err', style: const TextStyle(color: AppTheme.appError)),
              ),
            ),
            data: (data) {
              final isTripped = data['circuit_breaker_tripped'] == true;
              final isPolling = data['is_running_background_polling'] == true;
              final hasMemoryLock = data['has_memory_lock'] == true;

              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          theme,
                          title: 'Circuit Breaker',
                          value: isTripped ? 'TRIPPED' : 'NORMAL',
                          valueColor: isTripped ? AppTheme.appError : AppTheme.success,
                          icon: isTripped ? Icons.warning_amber_rounded : Icons.check_circle_outline,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          theme,
                          title: 'Memory Lock',
                          value: hasMemoryLock ? 'ACQUIRED' : 'RELEASED',
                          valueColor: hasMemoryLock ? AppTheme.info : theme.colorScheme.onSurfaceVariant,
                          icon: Icons.lock_outline,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatCard(
                          theme,
                          title: 'Background Polling',
                          value: isPolling ? 'ACTIVE' : 'INACTIVE',
                          valueColor: isPolling ? AppTheme.success : AppTheme.warning,
                          icon: Icons.sync_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatCard(
                          theme,
                          title: 'Worker ID',
                          value: '${data['worker_id'] ?? 'N/A'}',
                          valueColor: theme.colorScheme.onSurface,
                          icon: Icons.perm_device_information_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Detailed Engine State', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                          const Divider(),
                          _buildDetailRow(theme, 'Polling Interval', '${data['polling_interval_ms']} ms'),
                          _buildDetailRow(theme, 'Consecutive Failures', '${data['consecutive_polling_failures']}'),
                          _buildDetailRow(theme, 'Is Processing Queue', '${data['is_processing_queue']}'),
                          _buildDetailRow(theme, 'Is Shutting Down', '${data['is_shutting_down']}'),
                          _buildDetailRow(theme, 'Timestamp', _formatTimestamp(data['timestamp'] as int?)),
                          const SizedBox(height: 12),
                          Text('Database Lock Info', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                          const Divider(),
                          if ((data['db_lock_info'] as Map?)?.isEmpty ?? true)
                            const Text('No active DB lock record found.')
                          else ...[
                            _buildDetailRow(theme, 'Acquired By', '${data['db_lock_info']['acquired_by']}'),
                            _buildDetailRow(theme, 'Acquired At', _formatTimestamp(data['db_lock_info']['acquired_at'] as int?)),
                            _buildDetailRow(theme, 'Expires At', _formatTimestamp(data['db_lock_info']['expires_at'] as int?)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(ThemeData theme, {required String title, required String value, required Color valueColor, required IconData icon}) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(title, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant), overflow: TextOverflow.ellipsis)),
                Icon(icon, color: valueColor, size: 20),
              ],
            ),
            const SizedBox(height: 12),
            Text(value, style: theme.textTheme.titleLarge?.copyWith(color: valueColor, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(ThemeData theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          Text(value, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildQueueTab(BuildContext context, ThemeData theme) {
    final queueAsync = ref.watch(syncQueueItemsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        ref.invalidate(syncQueueItemsProvider);
      },
      child: queueAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(child: Text('Active sync queue is empty.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: items.length,
            separatorBuilder: (context, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              final status = item['status'] ?? 'UNKNOWN';
              Color statusColor = theme.colorScheme.onSurfaceVariant;
              if (status == 'PENDING') statusColor = AppTheme.warning;
              if (status == 'IN_FLIGHT' || status == 'INFLIGHT') statusColor = AppTheme.info;
              if (status == 'FAILED') statusColor = AppTheme.appError;

              return Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withAlpha(25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${item['operation_type']} • ${item['entity_name']}',
                              style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withAlpha(25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              status,
                              style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Entity ID: ${item['entity_id']}', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text('Mutation ID: ${item['id']}', style: theme.textTheme.bodySmall),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Priority: ${item['priority']}', style: theme.textTheme.bodySmall),
                          Text('Retries: ${item['retry_count']}/10', style: theme.textTheme.bodySmall),
                          Text('Next Retry: ${_formatTimestamp(item['next_retry_at'] as int?)}', style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDeadLetterTab(BuildContext context, ThemeData theme) {
    final dlqAsync = ref.watch(syncDeadLettersProvider);

    return RefreshIndicator(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        ref.invalidate(syncDeadLettersProvider);
      },
      child: dlqAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (items) {
          if (items.isEmpty) {
            return const Center(child: Text('Dead letter queue is empty.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: items.length,
            separatorBuilder: (context, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final item = items[index];

              return Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                borderOnForeground: true,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.appError.withAlpha(25),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${item['error_code']}',
                              style: const TextStyle(color: AppTheme.appError, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                          ElevatedButton.icon(
                            onPressed: () async {
                              HapticFeedback.mediumImpact();
                              final success = await ref.read(syncReplayOrchestratorProvider).retrySingleDeadLetter(item['id']);
                              ref.invalidate(syncDeadLettersProvider);
                              ref.invalidate(syncQueueItemsProvider);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(success ? 'Dead letter restored to queue.' : 'Failed to restore dead letter.')),
                                );
                              }
                            },
                            icon: const Icon(Icons.replay, size: 16),
                            label: const Text('Retry'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.success,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Entity: ${item['entity_name']} (${item['entity_id']})', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Text('Error: ${item['error_message']}', style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.appError)),
                      const SizedBox(height: 6),
                      Text('Failed At: ${_formatTimestamp(item['failed_at'] as int?)}', style: theme.textTheme.bodySmall),
                      const Divider(),
                      ExpansionTile(
                        title: Text('Payload & Stack Trace', style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                        tilePadding: EdgeInsets.zero,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            width: double.infinity,
                            decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest.withAlpha(50), borderRadius: BorderRadius.circular(8)),
                            child: Text('${item['payload']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                          ),
                          if (item['stack_trace'] != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(8),
                              width: double.infinity,
                              decoration: BoxDecoration(color: AppTheme.appError.withAlpha(15), borderRadius: BorderRadius.circular(8)),
                              child: Text('${item['stack_trace']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.appError)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildTelemetryTab(BuildContext context, ThemeData theme) {
    final logsAsync = ref.watch(syncTelemetryLogsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        ref.invalidate(syncTelemetryLogsProvider);
      },
      child: logsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (logs) {
          if (logs.isEmpty) {
            return const Center(child: Text('No telemetry logs recorded yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: logs.length,
            separatorBuilder: (context, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final log = logs[index];
              final eventType = log['event_type'] ?? 'INFO';
              Color eventColor = theme.colorScheme.primary;
              if (eventType.contains('ERROR') || eventType.contains('FAILED') || eventType.contains('DEAD_LETTER')) {
                eventColor = AppTheme.appError;
              } else if (eventType.contains('SUCCESS') || eventType.contains('COMPLETED')) {
                eventColor = AppTheme.success;
              } else if (eventType.contains('STARTED') || eventType.contains('RETRY')) {
                eventColor = AppTheme.warning;
              }

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: eventColor.withAlpha(25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            eventType,
                            style: TextStyle(color: eventColor, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ),
                        Text(_formatTimestamp(log['recorded_at'] as int?), style: theme.textTheme.bodySmall),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('${log['details']}', style: theme.textTheme.bodyMedium),
                    if (log['mutation_id'] != null) ...[
                      const SizedBox(height: 4),
                      Text('Mutation ID: ${log['mutation_id']}', style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildFieldHealthTab(BuildContext context, ThemeData theme) {
    final inst = ref.watch(fieldValidationInstrumentationProvider);
    final snapshot = inst.getOperationalSyncHealthSnapshot();
    final summary = inst.generateCrashEscalationSummary();

    return RefreshIndicator(
      onRefresh: () async {
        HapticFeedback.lightImpact();
        setState(() {});
      },
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // 1. Overall Health Snapshot Summary Banner
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            color: theme.colorScheme.primaryContainer.withAlpha(50),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.health_and_safety, color: theme.colorScheme.primary, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Operational Sync Health Snapshot',
                          style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
                        ),
                      ),
                      Text(
                        'Score: ${snapshot.anomalySummary.anomalyScore}/100',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Aggregated health metrics tracking anomaly scores, websocket stability, upload reliability, and replay degradation across field operations.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        label: Text('Anomaly Level: ${snapshot.anomalySummary.anomalyLevel}'),
                        backgroundColor: snapshot.anomalySummary.anomalyLevel == 'CRITICAL' ? AppTheme.appError.withAlpha(50) : (snapshot.anomalySummary.anomalyLevel == 'WARNING' ? AppTheme.warning.withAlpha(50) : AppTheme.success.withAlpha(50)),
                      ),
                      Chip(
                        label: Text('Websocket: ${snapshot.websocketStability.stabilityLevel}'),
                        backgroundColor: snapshot.websocketStability.stabilityLevel == 'UNSTABLE' ? AppTheme.appError.withAlpha(50) : AppTheme.success.withAlpha(50),
                      ),
                      Chip(
                        label: Text('Upload Reliability: ${snapshot.uploadReliability.reliabilityScore.toStringAsFixed(1)}%'),
                        backgroundColor: snapshot.uploadReliability.reliabilityScore < 80.0 ? AppTheme.warning.withAlpha(50) : AppTheme.success.withAlpha(50),
                      ),
                      Chip(
                        label: Text('Replay: ${snapshot.replayDegradation.isDegraded ? "DEGRADED" : "OPTIMAL"}'),
                        backgroundColor: snapshot.replayDegradation.isDegraded ? AppTheme.appError.withAlpha(50) : AppTheme.success.withAlpha(50),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Crash Escalation & Anomaly Intelligence
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Runtime Anomaly & Crash Escalation', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const Divider(),
                  _buildDetailRow(theme, 'Primary Failure Cluster', summary.primaryCluster),
                  _buildDetailRow(theme, 'Total Recent Crashes', '${summary.totalCrashes}'),
                  _buildDetailRow(theme, 'Recommended Action', summary.recommendedAction),
                  _buildDetailRow(theme, 'Immediate Escalation Required', summary.requiresImmediateEscalation ? 'YES' : 'NO'),
                  _buildDetailRow(theme, 'Circuit Breaker Status', inst.isCircuitBreakerTripped ? 'TRIPPED' : 'NORMAL'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 3. Field Beta Simulation & Verification Harness (Integration Testing)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Field Beta Simulation & Verification Tooling', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('Inject field-like failure scenarios and verify observability integrity in real-time.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  const Divider(),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateProlongedFieldUsage();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated Prolonged Field Usage (12h, 5000 mutations).')));
                        },
                        icon: const Icon(Icons.timer_outlined),
                        label: const Text('Prolonged Usage'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateOemBatteryRestriction();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated OEM Battery Restriction (Aggressive Doze).')));
                        },
                        icon: const Icon(Icons.battery_alert_outlined),
                        label: const Text('OEM Battery Restrict'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateReleaseReplayDegradation();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated Release Replay Degradation (500ms latency).')));
                        },
                        icon: const Icon(Icons.slow_motion_video_outlined),
                        label: const Text('Replay Degradation'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateWebsocketInstability();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated Websocket Instability (12 disconnects).')));
                        },
                        icon: const Icon(Icons.wifi_off_outlined),
                        label: const Text('Websocket Instability'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateLowMemoryReleaseRuntime();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated Low Memory Runtime (Critical memory pressure).')));
                        },
                        icon: const Icon(Icons.memory_outlined),
                        label: const Text('Low Memory Pressure'),
                      ),
                      ElevatedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          inst.simulateOfflineToOnlineRecovery();
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Simulated Offline-to-Online Recovery (14h offline, 250 mutations).')));
                        },
                        icon: const Icon(Icons.cloud_sync_outlined),
                        label: const Text('Offline Recovery'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final valid = inst.verifyTelemetryIntegrity();
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(valid ? 'Telemetry Integrity Verified: Valid' : 'Telemetry Integrity Verified: Issues Detected')));
                        },
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text('Verify Telemetry'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final valid = inst.verifyAnomalyScoringCorrectness();
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(valid ? 'Anomaly Scoring Verified: Correct' : 'Anomaly Scoring Verified: Incorrect')));
                        },
                        icon: const Icon(Icons.score_outlined),
                        label: const Text('Verify Anomaly Scoring'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final valid = inst.verifyReleaseStabilityInstrumentation();
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(valid ? 'Release Stability Verified: Stable' : 'Release Stability Verified: Unstable')));
                        },
                        icon: const Icon(Icons.security_outlined),
                        label: const Text('Verify Release Stability'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final valid = inst.verifyFieldSessionTraceContinuity();
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(valid ? 'Trace Continuity Verified: Continuous' : 'Trace Continuity Verified: Broken')));
                        },
                        icon: const Icon(Icons.timeline_outlined),
                        label: const Text('Verify Trace Continuity'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
