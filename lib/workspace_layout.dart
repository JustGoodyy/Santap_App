import 'package:flutter/material.dart';
typedef WorkspaceTab = ({String t, IconData i, IconData a, Widget w});
typedef WorkspaceBuilder = Widget Function(BuildContext context, List<WorkspaceTab> tabs,
    int index, ValueChanged<int> select, Widget content, List<Widget> actions, String role);
class WorkspaceLayout extends InheritedWidget {
  const WorkspaceLayout({super.key, required this.builder, this.landing, required super.child});
  final WidgetBuilder? landing;
  final WorkspaceBuilder builder;
  @override
  bool updateShouldNotify(WorkspaceLayout oldWidget) => oldWidget.builder != builder || oldWidget.landing != landing;
}
