import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

export '../data/json_offload.dart';

/// A [ChangeNotifier] that merges multiple [sources] ONCE (eliminating
/// per-`build` `Listenable.merge` listener churn) and optionally gates
/// notifications when hosted inside a [PageView] tab that is currently
/// offscreen.
///
/// While offscreen, updates from [sources] only flip an internal dirty flag
/// (zero rebuild cost). The instant the user switches or begins swiping toward
/// [tabIndex] (`(page - tabIndex).abs() < 0.999`), any pending dirty state is
/// flushed immediately so the incoming page renders up-to-date data with zero
/// stale flash.
class TabVisibilityListenable extends ChangeNotifier {
  TabVisibilityListenable({
    required List<Listenable> sources,
    this.pageController,
    this.activeTabListenable,
    this.tabIndex,
  }) : _sources = List<Listenable>.unmodifiable(sources) {
    _visible = _computeVisible();
    for (final s in _sources) {
      s.addListener(_onSourceChanged);
    }
    pageController?.addListener(_onPageChanged);
    activeTabListenable?.addListener(_onPageChanged);
  }

  final List<Listenable> _sources;
  final PageController? pageController;
  final ValueListenable<int>? activeTabListenable;
  final int? tabIndex;

  bool _visible = true;
  bool _dirty = false;
  bool _flushScheduled = false;
  bool _disposed = false;

  bool get isVisible => _visible;

  bool _computeVisible() {
    final idx = tabIndex;
    if (idx == null) return true;
    final pc = pageController;
    if (pc != null && pc.hasClients) {
      final pos = pc.position;
      if (pos.hasPixels && pos.hasViewportDimension) {
        final page = pc.page;
        if (page != null) {
          if ((page - idx).abs() < 0.999) return true;
          final active = activeTabListenable;
          return active != null && active.value == idx;
        }
      }
    }
    final active = activeTabListenable;
    if (active != null) return active.value == idx;
    if (pc != null) return pc.initialPage == idx;
    return true;
  }

  bool _isInBuildOrLayout() {
    try {
      final phase = SchedulerBinding.instance.schedulerPhase;
      return phase == SchedulerPhase.persistentCallbacks ||
          phase == SchedulerPhase.midFrameMicrotasks;
    } catch (_) {
      return false;
    }
  }

  void _emitSafe() {
    if (_disposed) return;
    if (_isInBuildOrLayout()) {
      if (_flushScheduled) return;
      _flushScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _flushScheduled = false;
        if (!_disposed && _visible) {
          notifyListeners();
        }
      });
      return;
    }
    notifyListeners();
  }

  void _onSourceChanged() {
    if (_disposed) return;
    if (_visible) {
      _emitSafe();
    } else {
      _dirty = true;
    }
  }

  void _onPageChanged() {
    if (_disposed) return;
    final nowVisible = _computeVisible();
    if (nowVisible == _visible) return;
    _visible = nowVisible;
    if (_visible && _dirty) {
      _dirty = false;
      _emitSafe();
    }
  }

  /// Forces an immediate visibility re-check (e.g., after `jumpToPage` or
  /// tab tap before the first scroll tick).
  void syncVisibility() => _onPageChanged();

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    pageController?.removeListener(_onPageChanged);
    activeTabListenable?.removeListener(_onPageChanged);
    for (final s in _sources) {
      s.removeListener(_onSourceChanged);
    }
    super.dispose();
  }
}

/// Lightweight merged [ChangeNotifier] cached inside a widget [State] so
/// `ListenableBuilder` never tears down and re-subscribes listeners on every
/// parent `build()`.
class MergedListenable extends ChangeNotifier {
  MergedListenable(List<Listenable> sources)
    : _sources = List<Listenable>.unmodifiable(sources) {
    for (final s in _sources) {
      s.addListener(_onChanged);
    }
  }

  final List<Listenable> _sources;
  bool _disposed = false;

  void _onChanged() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final s in _sources) {
      s.removeListener(_onChanged);
    }
    super.dispose();
  }
}
