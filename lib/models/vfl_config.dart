// lib/models/vfl_config.dart
import 'package:flutter/material.dart';

class VFLPageConfig {
  final Map<String, SectionConfig> sections;
  final List<String> vflConstraints;
  final EdgeInsets padding;
  
  VFLPageConfig({
    required this.sections,
    required this.vflConstraints,
    this.padding = const EdgeInsets.all(40),
  });
}

class SectionConfig {
  final String type;
  final Map<String, dynamic> props;
  
  SectionConfig({
    required this.type,
    required this.props,
  });
}