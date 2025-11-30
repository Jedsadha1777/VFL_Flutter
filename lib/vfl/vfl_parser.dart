// lib/vfl/vfl_parser.dart

enum VFLOrientation { horizontal, vertical }
enum VFLRelation { equal, greaterOrEqual, lessOrEqual }

class VFLConstraint {
  final String viewName;
  final VFLOrientation orientation;
  final String type; // 'size' or 'position'
  double? constant;
  final VFLRelation relation;
  String? relatedView;
  bool pinToSuperview;
  
  VFLConstraint({
    required this.viewName,
    required this.orientation,
    required this.type,
    this.constant,
    this.relation = VFLRelation.equal,
    this.relatedView,
    this.pinToSuperview = false,
  });
  
  @override
  String toString() => 'VFL{$viewName, ${orientation.name[0]}, $type, c=$constant, r=$relatedView, pin=$pinToSuperview}';
}

class VFLParser {
  static List<VFLConstraint> parse(String vfl) {
    final constraints = <VFLConstraint>[];
    
    final ori = vfl.startsWith('H:') ? VFLOrientation.horizontal : VFLOrientation.vertical;
    String s = vfl.replaceFirst(RegExp(r'^[HV]:'), '').trim();
    
    final startPin = s.startsWith('|');
    final endPin = s.endsWith('|');
    
    if (startPin) s = s.substring(1);
    if (endPin) s = s.substring(0, s.length - 1);
    
    // Parse tokens
    final tokens = <Map>[];
    final re = RegExp(r'-(\d+)-|\[([^\]]+)\]');
    
    for (final m in re.allMatches(s)) {
      if (m.group(1) != null) {
        tokens.add({'type': 'spacing', 'value': double.parse(m.group(1)!)});
      } else if (m.group(2) != null) {
        final def = m.group(2)!;
        final nameMatch = RegExp(r'^([^(]+)').firstMatch(def);
        final name = nameMatch?.group(1)?.trim() ?? def.trim();
        
        double? size;
        VFLRelation rel = VFLRelation.equal;
        String? relView;
        
        final sizeMatch = RegExp(r'\(([^)]+)\)').firstMatch(def);
        if (sizeMatch != null) {
          final sizeStr = sizeMatch.group(1)!.trim();
          
          if (sizeStr.contains('==')) {
            relView = sizeStr.replaceAll('==', '').trim();
          } else if (sizeStr.contains('>=')) {
            rel = VFLRelation.greaterOrEqual;
            size = double.tryParse(sizeStr.replaceAll('>=', '').trim());
          } else if (sizeStr.contains('<=')) {
            rel = VFLRelation.lessOrEqual;
            size = double.tryParse(sizeStr.replaceAll('<=', '').trim());
          } else {
            size = double.tryParse(sizeStr);
          }
        }
        
        tokens.add({
          'type': 'view',
          'name': name,
          'size': size,
          'relation': rel,
          'relView': relView,
        });
      }
    }
    
    // Build constraints
    String? prevView;
    double? leadingMargin;
    
    // Check for leading margin: |-20-[view]
    if (startPin && tokens.isNotEmpty && tokens[0]['type'] == 'spacing') {
      leadingMargin = tokens[0]['value'] as double;
    }
    
    for (int i = 0; i < tokens.length; i++) {
      final tok = tokens[i];
      
      if (tok['type'] != 'view') continue;
      
      final name = tok['name'] as String;
      final size = tok['size'] as double?;
      final rel = tok['relation'] as VFLRelation;
      final relView = tok['relView'] as String?;
      
      // SIZE constraint
      constraints.add(VFLConstraint(
        viewName: name,
        orientation: ori,
        type: 'size',
        constant: size,
        relation: rel,
        relatedView: relView, // For == constraints
      ));
      
      // POSITION constraint
      if (prevView == null && startPin) {
        // First view with leading edge
        constraints.add(VFLConstraint(
          viewName: name,
          orientation: ori,
          type: 'position',
          constant: leadingMargin ?? 0,
          pinToSuperview: true,
        ));
      } else if (prevView != null) {
        // Subsequent views - spacing from previous
        double? spacing;
        
        // Find spacing before this view
        for (int j = i - 1; j >= 0; j--) {
          if (tokens[j]['type'] == 'spacing') {
            spacing = tokens[j]['value'] as double;
            break;
          } else if (tokens[j]['type'] == 'view') {
            break;
          }
        }
        
        constraints.add(VFLConstraint(
          viewName: name,
          orientation: ori,
          type: 'position',
          constant: spacing ?? 0,
          relatedView: prevView,
        ));
      }
      
      prevView = name;
    }
    
    return constraints;
  }
}