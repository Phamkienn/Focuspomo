import 'package:flutter/foundation.dart';

import '../../data/task_repository.dart';
import '../../domain/task.dart';

/// The task list, kept in memory for the UI.
class TasksController extends ChangeNotifier {
  TasksController(this._repo) : _tasks = _repo.all();

  final TaskRepository _repo;
  List<PomoTask> _tasks;

  List<PomoTask> get tasks => List.unmodifiable(_tasks);

  /// Used when nothing else fits (there is always at least one task).
  PomoTask get first => _tasks.first;

  /// Finds archived tasks too.
  PomoTask? byId(String? id) {
    if (id == null) return null;
    for (final task in _tasks) {
      if (task.id == id) return task;
    }
    return _repo.byId(id);
  }

  bool isActive(String id) => _tasks.any((t) => t.id == id);

  PomoTask create(PomoTask draft) {
    final task = _repo.create(draft);
    _reload();
    return task;
  }

  void save(PomoTask task) {
    _repo.save(task);
    _reload();
  }

  /// The last task cannot be archived.
  bool archive(String id) {
    if (_tasks.length <= 1) return false;
    _repo.archive(id);
    _reload();
    return true;
  }

  void reorder(List<String> ids) {
    _repo.reorder(ids);
    _reload();
  }

  void _reload() {
    _tasks = _repo.all();
    notifyListeners();
  }
}
