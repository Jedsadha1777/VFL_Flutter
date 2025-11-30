// main.dart
import 'package:flutter/material.dart';
import 'form_configs/form_configs.dart';
import 'widgets/vfl_form_page.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VFL Form',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: FormViewer(),
    );
  }
}

class FormViewer extends StatefulWidget {
  @override
  _FormViewerState createState() => _FormViewerState();
}

class _FormViewerState extends State<FormViewer> {
  Map<String, dynamic> formData = {};
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Inspection Form'),
      ),
      body: SingleChildScrollView(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 595, // A4 width in points
          ),
          child: VFLFormPage(
            config: FormConfigs.inspectionForm,
            data: formData,
            onChanged: (key, value) {
              setState(() {
                formData[key] = value;
              });
            },
          ),
        ),
      ),
    );
  }
}