import 'child_mode.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'native_timers.dart';
import 'recipe_time.dart';

String timerCountdown(Map<String, dynamic> timer, DateTime now) {
  if (NativeTimers.isOffer(timer)) return 'Extra timer ready';
  final deadline = DateTime.fromMillisecondsSinceEpoch(
    (timer['deadline'] as num).toInt(),
  );
  final seconds = (deadline.difference(now).inMilliseconds / 1000).ceil();
  return seconds <= 0 ? 'Time is up' : formatRecipeTime(seconds, clock: true);
}

String cookingTimerStatus(
  BuildContext context,
  Map<String, dynamic> timer,
  DateTime now,
) => isCookingStartAlarm(timer)
    ? formatStartAlarmTime(
        context,
        DateTime.fromMillisecondsSinceEpoch((timer['deadline'] as num).toInt()),
        now: now,
      )
    : timerCountdown(timer, now);

/// Keeps native timers visible independently of the current page or recipe.
class ActiveTimerHost extends StatefulWidget {
  const ActiveTimerHost({
    super.key,
    required this.child,
    required this.navigatorKey,
  });
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  @override
  State<ActiveTimerHost> createState() => _ActiveTimerHostState();
}

class _ActiveTimerHostState extends State<ActiveTimerHost>
    with WidgetsBindingObserver {
  Timer? _ticker;
  bool _refreshing = false;
  bool _foreground = true;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    if (NativeTimers.supported) {
      WidgetsBinding.instance.addObserver(this);
      NativeTimers.active.addListener(_changed);
      unawaited(_refresh());
      _changed();
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      await NativeTimers.restore();
    } catch (_) {
      // Keep the last confirmed timers when a platform read fails.
    } finally {
      _refreshing = false;
    }
  }

  void _changed() {
    if (!mounted) return;
    if (_foreground &&
        NativeTimers.active.value.any(
          (row) => !NativeTimers.isOffer(row) && !NativeTimers.isSounding(row),
        )) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _changed();
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_refresh());
    _changed();
  }

  Future<void> _extend(String key) async {
    if (_adding || childMode.value) return;
    setState(() => _adding = true);
    try {
      final row = NativeTimers.active.value
          .where((r) => r['key'] == key)
          .firstOrNull;
      if (row != null && NativeTimers.isSounding(row)) {
        await NativeTimers.silence(key);
      } else {
        await NativeTimers.extend(key);
      }
    } catch (_) {
      final context = widget.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not add the remaining time. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NativeTimers.active.removeListener(_changed);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (childModeOf(context)) return widget.child;
    final timers = [...NativeTimers.active.value]
      ..sort((a, b) => (a['deadline'] as num).compareTo(b['deadline'] as num));
    if (!NativeTimers.supported || timers.isEmpty) return widget.child;
    final theme = Theme.of(context);
    final extension = NativeTimers.remainingExtension(timers.first);
    return Column(
      children: [
        Material(
          color: theme.colorScheme.secondaryContainer,
          child: SafeArea(
            bottom: false,
            child: ListTile(
              dense: true,
              leading: Icon(
                isCookingStartAlarm(timers.first)
                    ? Icons.alarm_outlined
                    : Icons.timer_outlined,
              ),
              title: Text(
                timers.length == 1
                    ? '${timers.first['title'] ?? 'Cooking timer'}'
                    : timers.any(isCookingStartAlarm)
                    ? '${timers.length} timers and alarms'
                    : '${timers.length} cooking timers',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                cookingTimerStatus(context, timers.first, DateTime.now()),
              ),
              trailing:
                  (extension > 0 ||
                      (NativeTimers.isSounding(timers.first) &&
                          !isCookingStartAlarm(timers.first)))
                  ? TextButton(
                      onPressed: _adding
                          ? null
                          : () => _extend(timers.first['key'] as String),
                      child: Text(
                        NativeTimers.isSounding(timers.first)
                            ? 'Silence'
                            : NativeTimers.isOffer(timers.first)
                            ? 'Start ${formatRecipeTime(extension)} timer'
                            : 'Add ${formatRecipeTime(extension)}',
                      ),
                    )
                  : const Icon(Icons.expand_more),
              onTap: () => showModalBottomSheet<void>(
                context: widget.navigatorKey.currentState!.overlay!.context,
                useSafeArea: true,
                isScrollControlled: true,
                showDragHandle: true,
                constraints: const BoxConstraints(maxWidth: 640),
                builder: (_) => const RunningTimersSheet(),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class RunningTimersSheet extends StatefulWidget {
  const RunningTimersSheet({super.key});
  @override
  State<RunningTimersSheet> createState() => _RunningTimersSheetState();
}

class _RunningTimersSheetState extends State<RunningTimersSheet>
    with WidgetsBindingObserver {
  Timer? _ticker;
  bool _foreground = true;
  final Set<String> _busy = {};
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NativeTimers.active.addListener(_changed);
    _changed();
  }

  void _changed() {
    if (_foreground &&
        NativeTimers.active.value.any(
          (row) => !NativeTimers.isOffer(row) && !NativeTimers.isSounding(row),
        )) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _changed();
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _changed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NativeTimers.active.removeListener(_changed);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _stop(String key, {bool extend = false}) async {
    if (childMode.value) return;
    setState(() {
      _busy.add(key);
      _error = null;
    });
    try {
      if (extend) {
        await NativeTimers.extend(key);
      } else {
        final row = NativeTimers.active.value
            .where((r) => r['key'] == key)
            .firstOrNull;
        if (row != null &&
            NativeTimers.isSounding(row) &&
            !isCookingStartAlarm(row)) {
          await NativeTimers.silence(key);
        } else {
          await NativeTimers.cancel(key);
          if (mounted) Navigator.of(context).pop();
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = extend
              ? 'Could not add the remaining time. Please try again.'
              : 'Could not stop this timer. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final readOnly = childModeOf(context);
    final rows = [...NativeTimers.active.value]
      ..sort((a, b) => (a['deadline'] as num).compareTo(b['deadline'] as num));
    return FractionallySizedBox(
      heightFactor: .6,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(
              'Cooking timers',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(liveRegion: true, child: Text(_error!)),
            ),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('No running timers'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, index) {
                      final row = rows[index];
                      final key = row['key'] as String;
                      final extension = NativeTimers.remainingExtension(row);
                      return ListTile(
                        leading: Icon(
                          isCookingStartAlarm(row)
                              ? Icons.alarm_outlined
                              : Icons.timer_outlined,
                        ),
                        title: Text('${row['title'] ?? 'Cooking timer'}'),
                        subtitle: Text(
                          cookingTimerStatus(context, row, DateTime.now()),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (extension > 0)
                              TextButton(
                                onPressed: readOnly || _busy.contains(key)
                                    ? null
                                    : () => _stop(key, extend: true),
                                child: Text(
                                  NativeTimers.isOffer(row)
                                      ? 'Start ${formatRecipeTime(extension)} timer'
                                      : 'Add ${formatRecipeTime(extension)}',
                                ),
                              ),
                            TextButton(
                              onPressed: readOnly || _busy.contains(key)
                                  ? null
                                  : () => _stop(key),
                              child: Text(
                                NativeTimers.isSounding(row) &&
                                        !isCookingStartAlarm(row)
                                    ? 'Silence'
                                    : 'Cancel',
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
