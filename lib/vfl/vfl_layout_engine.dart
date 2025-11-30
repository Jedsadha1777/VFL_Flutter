// lib/vfl/vfl_layout_engine.dart
import 'package:flutter/material.dart';
import 'vfl_parser.dart';

class VFLLayoutEngine {
  final Map<String, Widget> views;
  final Map<String, dynamic> viewData;
  final List<String> vflConstraints;
  
  VFLLayoutEngine({
    required this.views,
    required this.viewData,
    required this.vflConstraints,
  });
  
  Widget build(BuildContext context, BoxConstraints parentConstraints) {
    print('\n=== VFL Layout Engine ===');
    
    final layout = _solveVFL(parentConstraints);
    
    print('\n=== FINAL LAYOUT ===');
    layout.forEach((n, r) {
      final x = r['x']!.isFinite ? r['x']!.toInt() : 0;
      final y = r['y']!.isFinite ? r['y']!.toInt() : 0;
      final w = r['width']!.isFinite ? r['width']!.toInt() : 0;
      final h = r['height']!.isFinite ? r['height']!.toInt() : 0;
      print('$n: x=$x y=$y w=$w h=$h');
    });
    
    double maxY = 0;
    layout.forEach((n, r) {
      final y = r['y']!;
      final h = r['height']!;
      if (y.isFinite && h.isFinite) {
        final bottom = y + h;
        if (bottom > maxY) maxY = bottom;
      }
    });
    
    // Fallback if no valid heights
    if (maxY == 0 || !maxY.isFinite) {
      maxY = 600; // Default form height
    }
    
    print('📏 VFL Container height: $maxY');
    
    // ✅ Use SizedBox to give Stack a bounded constraint
    // Stack with Positioned children MUST have finite size
    return SizedBox(
      width: double.infinity,
      height: maxY,
      child: Stack(
        children: layout.entries.where((e) {
          final w = e.value['width']!;
          final h = e.value['height']!;
          return w > 0 && h > 0 && w.isFinite && h.isFinite;
        }).map((e) => Positioned(
          left: e.value['x']!,
          top: e.value['y']!,
          width: e.value['width']!,
          height: e.value['height']!,
          child: views[e.key] ?? SizedBox(),
        )).toList(),
      ),
    );
  }
  
  Map<String, Map<String, double>> _solveVFL(BoxConstraints box) {
    final layout = <String, Map<String, double>>{};
    for (final v in views.keys) {
      layout[v] = {'x': 0, 'y': 0, 'width': 0, 'height': 0};
    }
    
    // Process each VFL string independently
    for (final vfl in vflConstraints) {
      _processVFLChain(vfl, layout, box);
    }
    
    return layout;
  }
  
  void _processVFLChain(String vfl, Map<String, Map<String, double>> layout, BoxConstraints box) {
    print('\n--- Processing: $vfl ---');
    
    final constraints = VFLParser.parse(vfl);
    final isHorizontal = vfl.startsWith('H:');
    final containerSize = isHorizontal ? box.maxWidth : box.maxHeight;
    final dimension = isHorizontal ? 'width' : 'height';
    final position = isHorizontal ? 'x' : 'y';
    
    // Extract views in this chain
    final viewsInChain = constraints
        .where((c) => c.type == 'size')
        .map((c) => c.viewName)
        .toSet()
        .toList();
    
    print('Views in chain: $viewsInChain');
    
    // Step 1: Calculate sizes
    final sizes = <String, double>{};
    final sizeConstraints = constraints.where((c) => c.type == 'size').toList();
    
    // Group by view (take first occurrence)
    final viewSizes = <String, VFLConstraint>{};
    for (final c in sizeConstraints) {
      if (!viewSizes.containsKey(c.viewName)) {
        viewSizes[c.viewName] = c;
      }
    }
    
    // Calculate explicit sizes
    for (final entry in viewSizes.entries) {
      final name = entry.key;
      final c = entry.value;
      
      if (c.constant != null && c.relatedView == null) {
        sizes[name] = c.constant!;
        print('$name $dimension = ${c.constant} (explicit)');
      } else if (c.relatedView != null && c.relation == VFLRelation.equal) {
        // Mark as equal - will resolve later
        print('$name $dimension = (== ${c.relatedView})');
      } else {
        print('$name $dimension = (flexible)');
      }
    }
    
    // Calculate total used
    double totalExplicit = sizes.values.fold(0.0, (sum, s) => sum + s);
    
    // Calculate spacings from this VFL
    double totalSpacing = 0;
    final spacingMatches = RegExp(r'-(\d+)-').allMatches(vfl);
    for (final m in spacingMatches) {
      totalSpacing += double.parse(m.group(1)!);
    }
    
    print('Total explicit: $totalExplicit, spacing: $totalSpacing');
    
    // Calculate flexible sizes
    final remaining = containerSize - totalExplicit - totalSpacing;
    final flexibleViews = <String>[];
    final equalPairs = <List<String>>[];
    
    for (final entry in viewSizes.entries) {
      final name = entry.key;
      final c = entry.value;
      
      if (!sizes.containsKey(name)) {
        if (c.relatedView != null && c.relation == VFLRelation.equal) {
          final pair = [name, c.relatedView!];
          if (!equalPairs.any((p) => p.contains(name) || p.contains(c.relatedView!))) {
            equalPairs.add(pair);
          }
        } else {
          flexibleViews.add(name);
        }
      }
    }
    
    final flexCount = flexibleViews.length + equalPairs.length * 2;
    print('Remaining: $remaining, flex count: $flexCount');
    
    if (flexCount > 0 && remaining > 0 && remaining.isFinite) {
      final flexSize = remaining / flexCount;
      
      for (final name in flexibleViews) {
        sizes[name] = flexSize;
        print('$name $dimension = ${flexSize.isFinite ? flexSize.toInt() : 0} (flex)');
      }
      
      for (final pair in equalPairs) {
        sizes[pair[0]] = flexSize;
        sizes[pair[1]] = flexSize;
        print('${pair[0]} == ${pair[1]} $dimension = ${flexSize.isFinite ? flexSize.toInt() : 0}');
      }
    } else if (flexCount > 0 && !remaining.isFinite) {
      // Infinite container (vertical) - use intrinsic/default sizes
      for (final name in flexibleViews) {
        // Use explicit size from other chains if exists, otherwise default
        final currentSize = layout[name]![dimension]!;
        final defaultSize = dimension == 'height' ? 50.0 : 100.0;
        sizes[name] = currentSize > 0 ? currentSize : defaultSize;
        print('$name $dimension = ${sizes[name]!.toInt()} (intrinsic)');
      }
      
      for (final pair in equalPairs) {
        final currentSize = layout[pair[0]]![dimension]!;
        final defaultSize = dimension == 'height' ? 50.0 : 100.0;
        final size = currentSize > 0 ? currentSize : defaultSize;
        sizes[pair[0]] = size;
        sizes[pair[1]] = size;
        print('${pair[0]} == ${pair[1]} $dimension = ${size.toInt()} (intrinsic)');
      }
    } else if (flexCount > 0) {
      // Not enough space - distribute evenly anyway
      final minSize = 50.0;
      for (final name in flexibleViews) {
        sizes[name] = minSize;
        print('$name $dimension = ${minSize.toInt()} (min)');
      }
      for (final pair in equalPairs) {
        sizes[pair[0]] = minSize;
        sizes[pair[1]] = minSize;
        print('${pair[0]} == ${pair[1]} $dimension = ${minSize.toInt()} (min)');
      }
    }
    
    // Apply sizes to layout
    for (final entry in sizes.entries) {
      layout[entry.key]![dimension] = entry.value;
    }
    
    // Step 2: Calculate positions
    final posConstraints = constraints.where((c) => c.type == 'position').toList();
    
    for (final c in posConstraints) {
      if (c.pinToSuperview) {
        layout[c.viewName]![position] = c.constant ?? 0;
        print('${c.viewName} $position = ${c.constant} (pin)');
      } else if (c.relatedView != null) {
        final relPos = layout[c.relatedView]![position]!;
        final relSize = layout[c.relatedView]![dimension]!;
        final spacing = c.constant ?? 0;
        final pos = relPos + relSize + spacing;
        
        layout[c.viewName]![position] = pos;
        print('${c.viewName} $position = ${pos.isFinite ? pos.toInt() : 0} (after ${c.relatedView})');
      }
    }
  }
}