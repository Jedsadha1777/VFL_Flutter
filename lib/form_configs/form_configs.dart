// form_configs/form_configs.dart
import 'package:flutter/material.dart';
import '../models/vfl_config.dart';

class FormConfigs {
  static VFLPageConfig get inspectionForm => VFLPageConfig(
    sections: {
      'logo': SectionConfig(
        type: 'image',
        props: {
          'path': 'assets/logo.png',
        },
      ),
      'title': SectionConfig(
        type: 'text',
        props: {
          'text': 'แบบฟอร์มตรวจสอบรถยนต์',
          'fontSize': 20,
          'fontWeight': 'bold',
        },
      ),
      'subtitle': SectionConfig(
        type: 'text',
        props: {
          'text': 'Vehicle Inspection Form',
          'fontSize': 14,
        },
      ),
      'nameField': SectionConfig(
        type: 'field',
        props: {
          'label': 'ชื่อ',
          'key': 'name',
        },
      ),
      'dateField': SectionConfig(
        type: 'field',
        props: {
          'label': 'วันที่',
          'key': 'date',
          'type': 'date',
        },
      ),
      'inspectionTable': SectionConfig(
        type: 'checklist',
        props: {
          'title': 'รายการตรวจสอบรถยนต์',
          'items': [
            {'text': 'ระบบเครื่องยนต์ระบบเครื่องยนต์\n\nระบบเครื่องยนต์ระบบเครื่องยนต์ระบบ\nยนต์'},
            {'text': 'ระบบเบรก'},
            {'text': 'ระบบแก๊ทน้ำ'},
            {'text': 'ไฟส่องสว่าง'},
            {'text': 'ยางรถยนต์'},
          ],
        },
      ),
      'signature1': SectionConfig(
        type: 'signature',
        props: {'label': 'ผู้ตรวจสอบ'},
      ),
      'signature2': SectionConfig(
        type: 'signature',
        props: {'label': 'ผู้อนุมัติ'},
      ),
    },
    

    vflConstraints: [
        // Header
        'H:|-20-[logo(100)]-20-[title]-20-|',
        'H:[logo]-20-[subtitle]',
        'V:|-20-[logo(100)]',
        'V:|-30-[title(30)]-5-[subtitle(20)]',

        // Fields (name / date)
        'H:|-20-[nameField]-20-[dateField]-20-|',
        'V:[logo]-30-[nameField(40)]',
        'V:[subtitle]-20-[dateField(40)]',

        // Table
        'H:|-20-[inspectionTable]-20-|',
        'V:[nameField]-30-[inspectionTable(>=300)]',

        // Signatures (ต่อจาก table ตรงๆ)
        'H:|-40-[signature1(==signature2)]-40-[signature2]-40-|',
        
        // ใช้ constraint เดียวชัดๆ ให้ต่อจาก table 
        'V:[inspectionTable]-40-[signature1(120)]',
        'V:[inspectionTable]-40-[signature2(120)]',
      ],
    
    padding: EdgeInsets.all(20),
  );
}