import 'package:flutter/material.dart';
import '../models/vfl_config.dart';
import '../vfl/vfl_layout_engine.dart';
import 'form_components.dart';

class VFLFormPage extends StatelessWidget {
  final VFLPageConfig config;
  final Map<String, dynamic> data;
  final Function(String, dynamic) onChanged;
  
  const VFLFormPage({
    Key? key,
    required this.config,
    required this.data,
    required this.onChanged,
  }) : super(key: key);
  
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final views = <String, Widget>{};
        
        for (final entry in config.sections.entries) {
          views[entry.key] = _buildSection(context, entry.value);
        }
        
        final engine = VFLLayoutEngine(
          views: views,
          viewData: data,
          vflConstraints: config.vflConstraints,
        );
        
        // ✅ Calculate constraints AFTER deducting padding
        final padding = config.padding ?? EdgeInsets.zero;
        final availableWidth = constraints.maxWidth - padding.horizontal;
        final availableHeight = constraints.maxHeight - padding.vertical;
        
        final innerConstraints = BoxConstraints(
          maxWidth: availableWidth,
          maxHeight: availableHeight.isFinite ? availableHeight : double.infinity,
        );
        
        // ✅ Wrap in SingleChildScrollView
        return SingleChildScrollView(
          child: Container(
            padding: config.padding,
            child: engine.build(context, innerConstraints),
          ),
        );
      },
    );
  }
  
  Widget _buildSection(BuildContext context, SectionConfig section) {
    switch (section.type) {
      case 'image':
        return Image.asset(section.props['path'], fit: BoxFit.contain);
      case 'text':
        return Text(
          section.props['text'],
          style: TextStyle(
            fontSize: section.props['fontSize']?.toDouble() ?? 14,
            fontWeight: section.props['fontWeight'] == 'bold' ? FontWeight.bold : FontWeight.normal,
          ),
        );
      case 'field':
        return FormComponents.underlineField(
          label: section.props['label'],
          key: section.props['key'],
          data: data,
          onChanged: onChanged,
        );
      case 'checklist':
        return FormComponents.checklistTable(
          title: section.props['title'],
          items: List<Map<String, String>>.from(section.props['items']),
          data: data,
          onChanged: onChanged,
        );
      case 'signature':
        return Column(
          children: [
            Container(
              decoration: BoxDecoration(border: Border.all()),
              child: Center(child: Text('(ลายเซ็น)', style: TextStyle(color: Colors.grey))),
            ),
            SizedBox(height: 8),
            Text(section.props['label'], style: TextStyle(fontSize: 12)),
          ],
        );
      default:
        return SizedBox();
    }
  }
}