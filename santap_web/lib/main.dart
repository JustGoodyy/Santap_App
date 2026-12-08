import 'package:flutter/material.dart';
import 'package:katering_app/main.dart' show startSantap;
import 'package:katering_app/shop_session.dart';
import 'package:katering_app/workspace_layout.dart';
import 'landing.dart';

Future<void> main() => startSantap(layout: (app) => WorkspaceLayout(builder: desktop, landing: (_) => const SantapLanding(), child: app));

Widget desktop(BuildContext context,List<WorkspaceTab> tabs,int index,ValueChanged<int> select,
    Widget content,List<Widget> actions,String role) {
  final theme=Theme.of(context);
  return Scaffold(body:SafeArea(child:Row(children:[
    SizedBox(width:212,child:ColoredBox(color:theme.colorScheme.surface,child:ListView(
      padding:const EdgeInsets.fromLTRB(12,30,12,20),children:[
        Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Text('Santap',style:theme.textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.bold))),
        Padding(padding:const EdgeInsets.fromLTRB(12,4,12,24),child:Text('${shopSession.active.name} · $role')),
        for(var i=0;i<tabs.length;i++) ListTile(selected:i==index,selectedTileColor:theme.colorScheme.primary.withValues(alpha:.12),
          shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)), leading:Icon(i==index?tabs[i].a:tabs[i].i),
          title:Text(tabs[i].t),onTap:()=>select(i)),
      ]))),
    const VerticalDivider(width:1),
    Expanded(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(28,18,20,14),child:Row(children:[
        Expanded(child:Text(tabs[index].t,style:theme.textTheme.headlineSmall)),...actions])),
      const Divider(height:1),
      Expanded(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1240),
        child:LayoutBuilder(builder:(context,box)=>MediaQuery(data:MediaQuery.of(context).copyWith(size:box.biggest),
          child:KeyedSubtree(key:ValueKey(index),child:content)))))),
    ])),
  ])));
}
