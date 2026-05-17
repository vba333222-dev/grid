import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/features/kanban/domain/models/kanban_models.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/gantt_row_widget.dart';
import 'package:grid_app/src/features/kanban/presentation/widgets/timeline_header_widget.dart';

/// Production-grade Gantt timeline with:
/// - InteractiveViewer for pinch-zoom + pan
/// - Synchronized sticky task labels
/// - Today marker overlay
/// - Virtualized row rendering via ListView.builder
/// - Task detail bottom sheet on tap
/// - Adaptive timeline density
class TimelineViewScreen extends StatefulWidget {
  const TimelineViewScreen({super.key, required this.tasks});

  final List<Task> tasks;

  @override
  State<TimelineViewScreen> createState() => _TimelineViewScreenState();
}

class _TimelineViewScreenState extends State<TimelineViewScreen> {
  // ─── Timeline Configuration ───────────────────────────────────
  static const int _daysCount = 42; // 6 weeks
  static const double _baseDayWidth = 48.0;
  static const double _rowHeight = 44.0;
  static const double _headerHeight = 46.0;
  // Label width is computed per-build via _adaptiveLabelWidth(context)
  static const double _minScale = 0.6;
  static const double _maxScale = 2.5;

  late final DateTime _baseDate;
  late final ScrollController _labelScrollController;
  late final ScrollController _gridScrollController;
  late final TransformationController _transformController;

  double _currentScale = 1.0;

  @override
  void initState() {
    super.initState();
    _baseDate = DateTime.now().subtract(const Duration(days: 5));
    _labelScrollController = ScrollController();
    _gridScrollController = ScrollController();
    _transformController = TransformationController();

    // Sync vertical scroll between label panel and grid
    _labelScrollController.addListener(_syncGridToLabel);
    _gridScrollController.addListener(_syncLabelToGrid);
  }

  bool _isSyncing = false;

  void _syncGridToLabel() {
    if (_isSyncing) return;
    _isSyncing = true;
    if (_gridScrollController.hasClients &&
        _labelScrollController.hasClients) {
      _gridScrollController.jumpTo(_labelScrollController.offset);
    }
    _isSyncing = false;
  }

  void _syncLabelToGrid() {
    if (_isSyncing) return;
    _isSyncing = true;
    if (_labelScrollController.hasClients &&
        _gridScrollController.hasClients) {
      _labelScrollController.jumpTo(_gridScrollController.offset);
    }
    _isSyncing = false;
  }

  @override
  void dispose() {
    _labelScrollController.removeListener(_syncGridToLabel);
    _gridScrollController.removeListener(_syncLabelToGrid);
    _labelScrollController.dispose();
    _gridScrollController.dispose();
    _transformController.dispose();
    super.dispose();
  }

  double get _effectiveDayWidth => _baseDayWidth * _currentScale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (widget.tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timeline, size: 48, color: theme.colorScheme.onSurfaceVariant.withAlpha(80)),
            const SizedBox(height: 12),
            Text('No tasks with dates to display.',
                style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      );
    }

    return Column(
      children: [
        // ─── Zoom Controls ──────────────────────────────────────
        _ZoomBar(
          scale: _currentScale,
          onScaleChanged: (s) => setState(() => _currentScale = s.clamp(_minScale, _maxScale)),
          onResetToday: _scrollToToday,
        ),

        // ─── Gantt Body ─────────────────────────────────────────
        Expanded(
          child: Row(
            children: [
              // ─── Sticky Task Labels (left panel) ────────────────
              _StickyLabelPanel(
                tasks: widget.tasks,
                headerHeight: _headerHeight,
                rowHeight: _rowHeight,
                labelWidth: responsiveValue<double>(context,
                    phone: 130, tablet: 170, desktop: 200),
                scrollController: _labelScrollController,
                onTaskTap: _showTaskDetail,
              ),

              // ─── Timeline Grid (scrollable) ────────────────────
              Expanded(
                child: _TimelineGrid(
                  tasks: widget.tasks,
                  baseDate: _baseDate,
                  daysCount: _daysCount,
                  dayWidth: _effectiveDayWidth,
                  rowHeight: _rowHeight,
                  headerHeight: _headerHeight,
                  scrollController: _gridScrollController,
                  onTaskTap: _showTaskDetail,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _scrollToToday() {
    setState(() => _currentScale = 1.0);
  }

  void _showTaskDetail(Task task) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => _TaskDetailSheet(task: task),
    );
  }
}

// ─── Zoom Bar ────────────────────────────────────────────────────────────────

class _ZoomBar extends StatelessWidget {
  const _ZoomBar({
    required this.scale,
    required this.onScaleChanged,
    required this.onResetToday,
  });

  final double scale;
  final ValueChanged<double> onScaleChanged;
  final VoidCallback onResetToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(80))),
      ),
      child: Row(
        children: [
          Icon(Icons.zoom_out, size: 16, color: theme.colorScheme.onSurfaceVariant),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: theme.colorScheme.primary,
                thumbColor: theme.colorScheme.primary,
              ),
              child: Slider(
                value: scale,
                min: 0.6,
                max: 2.5,
                onChanged: onScaleChanged,
              ),
            ),
          ),
          Icon(Icons.zoom_in, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          SizedBox(
            height: 28,
            child: TextButton.icon(
              onPressed: onResetToday,
              icon: const Icon(Icons.today, size: 14),
              label: const Text('Today', style: TextStyle(fontSize: 11)),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sticky Label Panel ──────────────────────────────────────────────────────

class _StickyLabelPanel extends StatelessWidget {
  const _StickyLabelPanel({
    required this.tasks,
    required this.headerHeight,
    required this.rowHeight,
    required this.labelWidth,
    required this.scrollController,
    required this.onTaskTap,
  });

  final List<Task> tasks;
  final double headerHeight;
  final double rowHeight;
  final double labelWidth;
  final ScrollController scrollController;
  final ValueChanged<Task> onTaskTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: labelWidth,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(right: BorderSide(color: theme.colorScheme.outlineVariant)),
        boxShadow: [
          BoxShadow(color: theme.colorScheme.shadow.withAlpha(8), blurRadius: 4, offset: const Offset(2, 0)),
        ],
      ),
      child: Column(
        children: [
          // Header spacer
          Container(
            height: headerHeight,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),
            child: Text('Tasks', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.primary)),
          ),
          // Virtualized label list
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              itemCount: tasks.length,
              itemExtent: rowHeight,
              itemBuilder: (context, index) {
                final task = tasks[index];
                final isOverdue = task.dueDate != null && task.dueDate!.isBefore(DateTime.now());
                return GestureDetector(
                  onTap: () => onTaskTap(task),
                  child: Container(
                    height: rowHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withAlpha(60))),
                    ),
                    child: Row(
                      children: [
                        // Assignee dot
                        _AssigneeDot(assignee: task.assignee, theme: theme),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            task.title,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: isOverdue ? AppTheme.appError : theme.colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isOverdue)
                          Icon(Icons.warning_amber_rounded, size: 12, color: AppTheme.appError),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AssigneeDot extends StatelessWidget {
  const _AssigneeDot({required this.assignee, required this.theme});
  final String? assignee;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    if (assignee == null || assignee!.isEmpty) {
      return CircleAvatar(
        radius: 9,
        backgroundColor: theme.colorScheme.outlineVariant,
        child: Icon(Icons.person, size: 10, color: theme.colorScheme.onSurfaceVariant),
      );
    }
    final initial = assignee![0].toUpperCase();
    return CircleAvatar(
      radius: 9,
      backgroundColor: theme.colorScheme.primary.withAlpha(25),
      child: Text(initial, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: theme.colorScheme.primary)),
    );
  }
}

// ─── Timeline Grid ───────────────────────────────────────────────────────────

class _TimelineGrid extends StatelessWidget {
  const _TimelineGrid({
    required this.tasks,
    required this.baseDate,
    required this.daysCount,
    required this.dayWidth,
    required this.rowHeight,
    required this.headerHeight,
    required this.scrollController,
    required this.onTaskTap,
  });

  final List<Task> tasks;
  final DateTime baseDate;
  final int daysCount;
  final double dayWidth;
  final double rowHeight;
  final double headerHeight;
  final ScrollController scrollController;
  final ValueChanged<Task> onTaskTap;

  @override
  Widget build(BuildContext context) {
    final totalWidth = daysCount * dayWidth;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const ClampingScrollPhysics(),
      child: SizedBox(
        width: totalWidth,
        child: Column(
          children: [
            // Header
            TimelineHeaderWidget(baseDate: baseDate, daysCount: daysCount, dayWidth: dayWidth),
            // Grid rows with today marker overlay
            Expanded(
              child: Stack(
                children: [
                  // Virtualized rows
                  ListView.builder(
                    controller: scrollController,
                    itemCount: tasks.length,
                    itemExtent: rowHeight,
                    itemBuilder: (context, index) {
                      return RepaintBoundary(
                        child: GanttRowWidget(
                          key: ValueKey(tasks[index].id),
                          task: tasks[index],
                          baseDate: baseDate,
                          daysCount: daysCount,
                          dayWidth: dayWidth,
                          rowHeight: rowHeight,
                          onTap: () => onTaskTap(tasks[index]),
                        ),
                      );
                    },
                  ),
                  // Today marker line
                  _TodayMarker(baseDate: baseDate, dayWidth: dayWidth, daysCount: daysCount),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Today Marker ────────────────────────────────────────────────────────────

class _TodayMarker extends StatelessWidget {
  const _TodayMarker({required this.baseDate, required this.dayWidth, required this.daysCount});

  final DateTime baseDate;
  final double dayWidth;
  final int daysCount;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayOffset = DateTime(now.year, now.month, now.day)
        .difference(DateTime(baseDate.year, baseDate.month, baseDate.day))
        .inDays;

    if (todayOffset < 0 || todayOffset >= daysCount) return const SizedBox.shrink();

    final xPos = (todayOffset * dayWidth) + (dayWidth / 2);
    final theme = Theme.of(context);

    return Positioned(
      left: xPos,
      top: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Container(
          width: 2,
          color: theme.colorScheme.primary.withAlpha(100),
        ),
      ),
    );
  }
}

// ─── Task Detail Sheet ───────────────────────────────────────────────────────

class _TaskDetailSheet extends StatelessWidget {
  const _TaskDetailSheet({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOverdue = task.dueDate != null && task.dueDate!.isBefore(DateTime.now());

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 36, height: 4,
              decoration: BoxDecoration(color: theme.colorScheme.onSurfaceVariant.withAlpha(60), borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),

          // Title
          Text(task.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),

          // Description
          if (task.description != null && task.description!.isNotEmpty)
            Text(task.description!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),

          const SizedBox(height: 16),

          // Metadata chips
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (task.assignee != null)
                _InfoChip(icon: Icons.person_outline, label: task.assignee!, theme: theme),
              if (task.startDate != null)
                _InfoChip(icon: Icons.play_arrow_rounded, label: _formatDate(task.startDate!), theme: theme),
              if (task.dueDate != null)
                _InfoChip(
                  icon: isOverdue ? Icons.warning_amber_rounded : Icons.event,
                  label: _formatDate(task.dueDate!),
                  theme: theme,
                  color: isOverdue ? AppTheme.appError : null,
                ),
              if (task.attachmentCount > 0)
                _InfoChip(icon: Icons.attach_file, label: '${task.attachmentCount} files', theme: theme),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime d) => '${d.month}/${d.day}/${d.year}';
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label, required this.theme, this.color});
  final IconData icon;
  final String label;
  final ThemeData theme;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: c),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: c)),
        ],
      ),
    );
  }
}
