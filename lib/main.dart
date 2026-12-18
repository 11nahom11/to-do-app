import 'package:flutter/material.dart';

void main() => runApp(const TodoApp());

// ───────────────────────── Model & store ─────────────────────────

class Todo {
  final String id;
  String title;
  String note;
  DateTime? due;
  bool done;

  Todo({
    required this.id,
    required this.title,
    this.note = '',
    this.due,
    this.done = false,
  });
}

class TodoStore extends ChangeNotifier {
  final List<Todo> _todos = [];
  int _nextId = 1;

  List<Todo> get todos => List.unmodifiable(_todos);

  Todo? byId(String id) {
    for (final t in _todos) {
      if (t.id == id) return t;
    }
    return null;
  }

  void create({required String title, String note = '', DateTime? due}) {
    _todos.add(Todo(id: '${_nextId++}', title: title, note: note, due: due));
    notifyListeners();
  }

  void update(Todo todo,
      {required String title, required String note, DateTime? due}) {
    todo.title = title;
    todo.note = note;
    todo.due = due;
    notifyListeners();
  }

  void toggle(Todo todo) {
    todo.done = !todo.done;
    notifyListeners();
  }

  /// Removes the todo and returns the index it had (for Undo).
  int remove(Todo todo) {
    final index = _todos.indexOf(todo);
    if (index != -1) {
      _todos.removeAt(index);
      notifyListeners();
    }
    return index;
  }

  void restore(Todo todo, int index) {
    final pos = index.clamp(0, _todos.length);
    _todos.insert(pos, todo);
    notifyListeners();
  }
}

final TodoStore store = TodoStore();

String formatDate(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

void deleteWithUndo(ScaffoldMessengerState messenger, Todo todo) {
  final index = store.remove(todo);
  if (index == -1) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text('Deleted "${todo.title}"'),
        action: SnackBarAction(
          label: 'UNDO',
          onPressed: () => store.restore(todo, index),
        ),
      ),
    );
}

// ───────────────────────── App & routing ─────────────────────────

class TodoApp extends StatelessWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Todos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      initialRoute: '/',
      onGenerateRoute: (settings) {
        final uri = Uri.parse(settings.name ?? '/');
        final seg = uri.pathSegments;

        Widget page;
        if (seg.isEmpty) {
          page = const TodoListPage(); // "/"
        } else if (seg.length == 2 && seg[0] == 'todo' && seg[1] == 'new') {
          page = const TodoDetailPage(); // "/todo/new"
        } else if (seg.length == 2 && seg[0] == 'todo') {
          page = TodoDetailPage(id: seg[1]); // "/todo/:id"
        } else {
          page = const TodoListPage();
        }
        return MaterialPageRoute(builder: (_) => page, settings: settings);
      },
    );
  }
}

// ───────────────────────── Screen 1: list ─────────────────────────

class TodoListPage extends StatelessWidget {
  const TodoListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Todos')),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add todo',
        onPressed: () => Navigator.pushNamed(context, '/todo/new'),
        child: const Icon(Icons.add),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final todos = store.todos;
          if (todos.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No todos yet.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pushNamed(context, '/todo/new'),
                    child: const Text('Add your first todo'),
                  ),
                ],
              ),
            );
          }
          return ListView.separated(
            itemCount: todos.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final todo = todos[i];
              final today = DateTime.now();
              final overdue = !todo.done &&
                  todo.due != null &&
                  todo.due!.isBefore(DateTime(today.year, today.month, today.day));
              return ListTile(
                leading: Checkbox(
                  value: todo.done,
                  onChanged: (_) => store.toggle(todo),
                ),
                title: Text(
                  todo.title,
                  style: TextStyle(
                    decoration: todo.done ? TextDecoration.lineThrough : null,
                    color: todo.done ? Colors.grey : null,
                  ),
                ),
                subtitle: todo.due == null
                    ? null
                    : Text(
                        'Due ${formatDate(todo.due!)}',
                        style: TextStyle(color: overdue ? Colors.red : null),
                      ),
                trailing: IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () =>
                      deleteWithUndo(ScaffoldMessenger.of(context), todo),
                ),
                onTap: () => Navigator.pushNamed(context, '/todo/${todo.id}'),
              );
            },
          );
        },
      ),
    );
  }
}

// ───────────────────────── Screen 2: detail ─────────────────────────

class TodoDetailPage extends StatefulWidget {
  /// null → new todo ("/todo/new"); otherwise the id from "/todo/:id".
  final String? id;
  const TodoDetailPage({super.key, this.id});

  @override
  State<TodoDetailPage> createState() => _TodoDetailPageState();
}

class _TodoDetailPageState extends State<TodoDetailPage> {
  late final Todo? _todo;
  late final bool _notFound;
  late final TextEditingController _title;
  late final TextEditingController _note;
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    _todo = widget.id == null ? null : store.byId(widget.id!);
    _notFound = widget.id != null && _todo == null;
    _title = TextEditingController(text: _todo?.title ?? '');
    _note = TextEditingController(text: _todo?.note ?? '');
    _due = _todo?.due;
    _title.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _canSave => _title.text.trim().isNotEmpty;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _due = picked);
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final note = _note.text.trim();
    if (_todo == null) {
      store.create(title: title, note: note, due: _due);
    } else {
      store.update(_todo!, title: title, note: note, due: _due);
    }
    Navigator.pop(context);
  }

  void _delete() {
    final todo = _todo!;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    deleteWithUndo(messenger, todo);
  }

  @override
  Widget build(BuildContext context) {
    if (_notFound) {
      return Scaffold(
        appBar: AppBar(title: const Text('Todo')),
        body: const Center(child: Text('Todo not found')),
      );
    }

    final isNew = _todo == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'New todo' : 'Edit todo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            autofocus: isNew,
            decoration: const InputDecoration(
              labelText: 'Title *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event),
                  label: Text(_due == null
                      ? 'Set due date (optional)'
                      : 'Due ${formatDate(_due!)}'),
                ),
              ),
              if (_due != null)
                IconButton(
                  tooltip: 'Clear due date',
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() => _due = null),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _canSave ? _save : null, // disabled while title empty
            child: const Text('Save'),
          ),
          if (!isNew) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
            ),
          ],
        ],
      ),
    );
  }
}