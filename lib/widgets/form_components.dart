// lib/widgets/form_components.dart
import 'package:flutter/material.dart';
import 'advanced_table.dart';

class FormComponents {
  /// Simple underline field with optional date picker
  static Widget underlineField({
    required String label,
    required String key,
    required Map<String, dynamic> data,
    required Function(String, dynamic) onChanged,
    String? type,
  }) {
    // Date picker field
    if (type == 'date') {
      return Row(
        children: [
          Text(label, style: TextStyle(fontSize: 14)),
          SizedBox(width: 8),
          Expanded(
            child: Builder(
              builder: (context) => InkWell(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (date != null) {
                    onChanged(key, '${date.day}/${date.month}/${date.year}');
                  }
                },
                child: Container(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: Colors.grey)),
                  ),
                  child: Text(
                    data[key]?.toString() ?? 'เลือกวันที่',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    
    // Regular text field
    return Row(
      children: [
        Text(label, style: TextStyle(fontSize: 14)),
        SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: TextEditingController(text: data[key]?.toString() ?? ''),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
              border: UnderlineInputBorder(),
            ),
            onChanged: (value) => onChanged(key, value),
          ),
        ),
      ],
    );
  }
  
  /// Checklist table using AdvancedTable
  static Widget checklistTable({
    required String title,
    required List<Map<String, String>> items,
    required Map<String, dynamic> data,
    required Function(String, dynamic) onChanged,
  }) {
    print('=== Building checklistTable ===');
    print('Title: $title');
    print('Items count: ${items.length}');
    
    try {
      // Build table config from items
      final rows = <Map<String, dynamic>>[];
      
      // Header row
      rows.add({
        'cells': [
          {
            'type': 'diagonal',
            'topLeft': 'รายการ',
            'bottomRight': 'ผล',
            'rowspan': 2,
          },
          {
            'type': 'text',
            'value': 'ผลการตรวจสอบ',
            'textAlign': 'center',
            'fontWeight': 'bold',
            'colspan': 3,
          },
          {
            'type': 'text',
            'value': 'หมายเหตุ',
            'textAlign': 'center',
            'fontWeight': 'bold',
            'rowspan': 2,
          },
        ],
      });
      
      // Sub-header row
      rows.add({
        'cells': [
          {
            'type': 'text',
            'value': 'ปกติ',
            'textAlign': 'center',
            'fontSize': 11,
          },
          {
            'type': 'text',
            'value': 'ผิดปกติถูกต้อง',
            'textAlign': 'center',
            'fontSize': 11,
          },
          {
            'type': 'text',
            'value': 'ต้องซ่อม',
            'textAlign': 'center',
            'fontSize': 11,
          },
        ],
      });
      
      // Data rows
      for (int i = 0; i < items.length; i++) {
        final item = items[i];
        final itemKey = 'item_$i';
        
        rows.add({
          'cells': [
            {
              'type': 'text',
              'value': '${i + 1}. ${item['text'] ?? ''}',
              'fontSize': 11,
            },
            {
              'type': 'checkbox',
              'key': '${itemKey}_normal',
            },
            {
              'type': 'checkbox',
              'key': '${itemKey}_abnormal',
            },
            {
              'type': 'checkbox',
              'key': '${itemKey}_repair',
            },
            {
              'type': 'input',
              'key': '${itemKey}_note',
              'placeholder': 'ระบุรายละเอียด',
            },
          ],
        });
      }
      
      // Footer row
      rows.add({
        'cells': [
          {
            'type': 'text',
            'value': 'สรุปผลการตรวจสอบ',
            'fontWeight': 'bold',
            'fontSize': 11,
          },
          {
            'type': 'input',
            'key': 'summary',
            'colspan': 4,
          },
        ],
      });
      
      final tableConfig = {
        'title': title,
        'borderWidth': 1.0,
        'borderColor': '#000000',
        'rows': rows,
      };
      
      print('Table config created with ${rows.length} rows');
      
      return AdvancedTable(
        config: tableConfig,
        data: data,
        onChanged: onChanged,
      );
    } catch (e, stack) {
      print('ERROR in checklistTable: $e');
      print('Stack: $stack');
      return Container(
        color: Colors.red.shade100,
        padding: EdgeInsets.all(16),
        child: Text('Error building table: $e'),
      );
    }
  }
}