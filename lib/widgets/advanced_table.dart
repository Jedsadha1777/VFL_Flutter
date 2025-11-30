// lib/widgets/advanced_table.dart
// 2-Pass Table Layout - FINAL VERSION
// Fixes: #1-3, #6-9, #12-13, #17-19 (done)
// NEW: #4 spacing in matrix, #16 no cell padding, #20 normalize step
import 'dart:math' as math;
import 'package:flutter/material.dart';

class AdvancedTable extends StatefulWidget {
  final Map<String, dynamic> config;
  final Map<String, dynamic> data;
  final Function(String, dynamic) onChanged;

  const AdvancedTable({
    Key? key,
    required this.config,
    required this.data,
    required this.onChanged,
  }) : super(key: key);

  @override
  _AdvancedTableState createState() => _AdvancedTableState();
}

class _AdvancedTableState extends State<AdvancedTable> {
  @override
  Widget build(BuildContext context) {
    final title = widget.config['title'] as String?;
    final borderWidth =
        (widget.config['borderWidth'] as num?)?.toDouble() ?? 1.0;
    final borderColor =
        _parseColor(widget.config['borderColor'] as String?) ?? Colors.black87;
    final rows = widget.config['rows'] as List<dynamic>? ?? [];

    if (rows.isEmpty) return SizedBox();

    return LayoutBuilder(
      builder: (context, constraints) {
        print('🎯 Outer LayoutBuilder constraints: max=${constraints.maxWidth}, min=${constraints.minWidth}');
        final maxWidth =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 1200.0;
        final maxHeight = constraints.maxHeight;

        Widget table = _TwoPassTable(
          rows: rows,
          borderWidth: borderWidth,
          borderColor: borderColor,
          maxWidth: maxWidth,
          data: widget.data,
          onChanged: widget.onChanged,
        );

        final title = widget.config['title'] as String?;
        
        // ไม่ใส่ scroll ใน table เลย - ให้ form page จัดการ scroll!
        // เพราะ signatures อยู่นอก table (ต่อจาก table ใน VFL)
        
        return OverflowBox(
          alignment: Alignment.topLeft,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null && title.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    title,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              table,
            ],
          ),
        );
      },
    );
  }

  Color? _parseColor(String? colorStr) {
    if (colorStr == null) return null;
    try {
      final hex = colorStr.replaceAll('#', '');
      if (hex.length == 6) return Color(int.parse('FF$hex', radix: 16));
    } catch (e) {}
    return null;
  }
}

class CellMeasurement {
  final int row;
  final int col;
  final int rowspan;
  final int colspan;
  final double width;
  final double height;
  final bool isOccupied;

  CellMeasurement({
    required this.row,
    required this.col,
    required this.rowspan,
    required this.colspan,
    required this.width,
    required this.height,
    this.isOccupied = false,
  });
}

/// FIX #20: Normalized table data structure
class NormalizedTableData {
  final List<double> colWidths;
  final List<double> rowHeights;
  final List<double> colPositions; // FIX #4: Pre-calculated X positions
  final List<double> rowPositions; // FIX #4: Pre-calculated Y positions
  final double totalWidth;
  final double totalHeight;

  NormalizedTableData({
    required this.colWidths,
    required this.rowHeights,
    required this.colPositions,
    required this.rowPositions,
    required this.totalWidth,
    required this.totalHeight,
  });
}

class _TwoPassTable extends StatefulWidget {
  final List<dynamic> rows;
  final double borderWidth;
  final Color borderColor;
  final double maxWidth;
  final Map<String, dynamic> data;
  final Function(String, dynamic) onChanged;

  const _TwoPassTable({
    Key? key,
    required this.rows,
    required this.borderWidth,
    required this.borderColor,
    required this.maxWidth,
    required this.data,
    required this.onChanged,
  }) : super(key: key);

  @override
  _TwoPassTableState createState() => _TwoPassTableState();
}

class _TwoPassTableState extends State<_TwoPassTable> {
  final Map<String, GlobalKey> _cellKeys = {};
  final Map<String, TextEditingController> _controllers = {};
  List<List<CellMeasurement>>? _measurements;
  NormalizedTableData? _normalizedData; // FIX #20
  int _measurementPhase = 0;
  
  // FIX #14: Cache for interactive widget sizes
  final Map<String, Size> _cachedSizes = {};
  int _cacheHits = 0;
  int _cacheMisses = 0;
  
  // Cache สำหรับ rescaled data ป้องกันกระพริบ!
  double? _lastRescaleWidth;
  NormalizedTableData? _rescaledData;

  @override
  void initState() {
    super.initState();
    _initializeKeys();
    _initializeControllers();
  }

  @override
  void didUpdateWidget(_TwoPassTable oldWidget) {
    super.didUpdateWidget(oldWidget);

    bool structureChanged = false;

    if (widget.rows.length != oldWidget.rows.length) {
      structureChanged = true;
    } else {
      for (int i = 0; i < widget.rows.length; i++) {
        final oldCells = oldWidget.rows[i]['cells'] as List<dynamic>? ?? [];
        final newCells = widget.rows[i]['cells'] as List<dynamic>? ?? [];

        if (oldCells.length != newCells.length) {
          structureChanged = true;
          break;
        }

        for (int j = 0; j < oldCells.length; j++) {
          final oldCell = oldCells[j];
          final newCell = newCells[j];

          if (oldCell['type'] != newCell['type'] ||
              oldCell['rowspan'] != newCell['rowspan'] ||
              oldCell['colspan'] != newCell['colspan']) {
            structureChanged = true;
            break;
          }
        }

        if (structureChanged) break;
      }
    }

    if (structureChanged) {
      _initializeKeys();
      _initializeControllers();
      setState(() {
        _measurements = null;
        _normalizedData = null;
        _measurementPhase = 0;
        _lastRescaleWidth = null;  // Clear cache!
        _rescaledData = null;
      });
    }
    // ไม่ reset เมื่อ maxWidth เปลี่ยน → ใช้ dynamic rescaling ใน _buildPass2 แทน!
  }

  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _initializeControllers() {
    _controllers.clear();

    for (final row in widget.rows) {
      final cells = row['cells'] as List<dynamic>? ?? [];
      for (final cell in cells) {
        final key = cell['key'] as String?;
        if (key != null &&
            (cell['type'] == 'input' || cell['type'] == 'text-input')) {
          final initialValue = widget.data[key]?.toString() ?? '';
          _controllers[key] = TextEditingController(text: initialValue);
        }
      }
    }
  }

  void _initializeKeys() {
    _cellKeys.clear();
    final occupiedCells = <String>{};

    for (int r = 0; r < widget.rows.length; r++) {
      final cells = widget.rows[r]['cells'] as List<dynamic>? ?? [];
      int currentCol = 0;

      for (int c = 0; c < cells.length; c++) {
        while (occupiedCells.contains('$r-$currentCol')) {
          currentCol++;
        }

        final cell = cells[c];
        final colspan = cell['colspan'] as int? ?? 1;
        final rowspan = cell['rowspan'] as int? ?? 1;

        _cellKeys['$r-$currentCol'] = GlobalKey();

        for (int rs = 0; rs < rowspan; rs++) {
          for (int cs = 0; cs < colspan; cs++) {
            occupiedCells.add('${r + rs}-${currentCol + cs}');
          }
        }

        currentCol += colspan;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_normalizedData == null) {
      // 2-frame measurement
      if (_measurementPhase == 0) {
        // Phase 0: Initial render
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            print('⏩ Phase 0 → Phase 1');
            setState(() {
              _measurementPhase = 1;
            });
          }
        });
        return _buildPass1();
      } else if (_measurementPhase == 1) {
        // Phase 1: Widgets rendered, now measure
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _normalizedData == null) {
            print('⏩ Phase 1 → Measuring');
            _performMeasurement();
            if (mounted && _normalizedData != null) {
              print('⏩ Measurement done → Phase 2');
              setState(() {
                _measurementPhase = 2;
              });
            }
          }
        });
        return _buildPass1();
      } else {
        // Phase 2: Should have data, but check
        if (_normalizedData == null) {
          print('⚠️ WARNING: Phase 2 but no normalized data! Resetting...');
          setState(() {
            _measurementPhase = 0;
          });
          return _buildPass1();
        }
        return _buildPass2();
      }
    } else {
      return _buildPass2();
    }
  }

  Widget _buildPass1() {
    print('\n=== BUILDING PASS 1 (Phase: $_measurementPhase) ===');
    
    final occupiedCells = <String>{};
    final rowWidgets = <Widget>[];

    for (int r = 0; r < widget.rows.length; r++) {
      final row = widget.rows[r];
      final cells = row['cells'] as List<dynamic>? ?? [];
      final cellWidgets = <Widget>[];
      int currentCol = 0;

      for (int c = 0; c < cells.length; c++) {
        while (occupiedCells.contains('$r-$currentCol')) {
          currentCol++;
        }

        final cell = cells[c];
        final key = _cellKeys['$r-$currentCol']!;
        final colspan = cell['colspan'] as int? ?? 1;
        final rowspan = cell['rowspan'] as int? ?? 1;

        for (int rs = 0; rs < rowspan; rs++) {
          for (int cs = 0; cs < colspan; cs++) {
            occupiedCells.add('${r + rs}-${currentCol + cs}');
          }
        }

        cellWidgets.add(
          RepaintBoundary(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: 20.0 * colspan,  // ลดจาก 40.0 เพื่อให้ input fields พอดี
                maxWidth: 300.0 * colspan,
              ),
              child: Container(
                key: key,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: widget.borderColor,
                    width: widget.borderWidth,
                  ),
                ),
                child: _buildCellContent(cell, isPass1: true),
              ),
            ),
          ),
        );

        currentCol += colspan;
      }

      rowWidgets.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: cellWidgets,
        ),
      );
    }

    return Offstage(
      offstage: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rowWidgets,
      ),
    );
  }

  void _performMeasurement() {
    print('\n=== PERFORMING MEASUREMENT ===');
    
    final grid = _buildCellGrid();
    if (grid.isEmpty) return;

    final numRows = grid.length;
    final numCols = grid[0].length;

    print('Grid size: $numRows rows × $numCols cols');

    final measurements = List.generate(
      numRows,
      (r) => List.generate(
        numCols,
        (c) => CellMeasurement(
          row: r,
          col: c,
          rowspan: 1,
          colspan: 1,
          width: 0,
          height: 0,
          isOccupied: true,
        ),
      ),
    );

    final occupiedCells = <String>{};

    // Measure all cells
    for (int r = 0; r < widget.rows.length; r++) {
      final cells = widget.rows[r]['cells'] as List<dynamic>? ?? [];
      int currentCol = 0;

      for (int c = 0; c < cells.length; c++) {
        while (occupiedCells.contains('$r-$currentCol')) {
          currentCol++;
        }

        final cell = cells[c];
        final rowspan = cell['rowspan'] as int? ?? 1;
        final colspan = cell['colspan'] as int? ?? 1;
        final cellType = cell['type'] as String?;

        final key = _cellKeys['$r-$currentCol'];
        final renderBox = key?.currentContext?.findRenderObject() as RenderBox?;

        if (renderBox != null && currentCol < numCols) {
          var size = renderBox.size;
          
          // FIX #14: Check cache for interactive widgets
          final cacheKey = '$r-$currentCol-$cellType';
          final isInteractive = cellType == 'input' || cellType == 'dropdown' || cellType == 'checkbox';
          
          if (size.width > 0 && size.height > 0) {
            if (isInteractive && _cachedSizes.containsKey(cacheKey)) {
              final cachedSize = _cachedSizes[cacheKey]!;
              final widthDiff = (cachedSize.width - size.width).abs();
              final heightDiff = (cachedSize.height - size.height).abs();
              
              // If size hasn't changed significantly, use cached
              if (widthDiff < 1.0 && heightDiff < 1.0) {
                size = cachedSize;
                _cacheHits++;
              } else {
                // Size changed, update cache
                _cachedSizes[cacheKey] = size;
                _cacheMisses++;
              }
            } else if (isInteractive) {
              // First time measuring this interactive widget
              _cachedSizes[cacheKey] = size;
              _cacheMisses++;
            }
            
            print('Cell [$r][$currentCol]: ${size.width.toStringAsFixed(1)} × ${size.height.toStringAsFixed(1)}${isInteractive && _cachedSizes.containsKey(cacheKey) ? ' (cached)' : ''}');
            
            measurements[r][currentCol] = CellMeasurement(
              row: r,
              col: currentCol,
              rowspan: rowspan,
              colspan: colspan,
              width: size.width,
              height: size.height,
              isOccupied: false,
            );
          }

          for (int dr = 0; dr < rowspan; dr++) {
            for (int dc = 0; dc < colspan; dc++) {
              final occRow = r + dr;
              final occCol = currentCol + dc;
              occupiedCells.add('$occRow-$occCol');

              if (occRow < numRows && occCol < numCols) {
                if (dr > 0 || dc > 0) {
                  measurements[occRow][occCol] = CellMeasurement(
                    row: occRow,
                    col: occCol,
                    rowspan: 1,
                    colspan: 1,
                    width: 0,
                    height: 0,
                    isOccupied: true,
                  );
                }
              }
            }
          }
        }

        currentCol += colspan;
      }
    }

    _measurements = measurements;

    // FIX #20: Normalize all data
    _normalizedData = _normalizeTableData(measurements, numRows, numCols);
    
    print('✅ Normalization complete');
    print('Final widths: ${_normalizedData!.colWidths}');
    print('Final heights: ${_normalizedData!.rowHeights}');
    print('Total size: ${_normalizedData!.totalWidth} × ${_normalizedData!.totalHeight}');
    
    // FIX #14: Cache statistics
    if (_cacheHits > 0 || _cacheMisses > 0) {
      final total = _cacheHits + _cacheMisses;
      final hitRate = (_cacheHits / total * 100).toStringAsFixed(1);
      print('📦 Cache stats: $_cacheHits hits / $_cacheMisses misses ($hitRate% hit rate)');
    }
  }

  /// FIX #20: Normalize table data with spacing/borders calculated
  NormalizedTableData _normalizeTableData(
    List<List<CellMeasurement>> measurements,
    int numRows,
    int numCols,
  ) {
    return _normalizeTableDataWithWidth(measurements, numRows, numCols, widget.maxWidth);
  }

  /// Normalize table with specific target width
  NormalizedTableData _normalizeTableDataWithWidth(
    List<List<CellMeasurement>> measurements,
    int numRows,
    int numCols,
    double targetWidth,
  ) {
    print('\n=== NORMALIZING TABLE DATA (target: ${targetWidth.toStringAsFixed(1)}px) ===');

    // STEP 1: Calculate initial column widths
    var colWidths = List.filled(numCols, 0.0);

    for (int c = 0; c < numCols; c++) {
      for (int r = 0; r < numRows; r++) {
        final m = measurements[r][c];
        if (!m.isOccupied && m.colspan == 1) {
          if (m.width > colWidths[c]) {
            colWidths[c] = m.width;
          }
        }
      }
    }

    // Apply constraints
    for (int c = 0; c < numCols; c++) {
      colWidths[c] = colWidths[c].clamp(20.0, 300.0);  // ลด min จาก 40px เพื่อให้ input columns แคบลงได้
    }

    print('Initial column widths: $colWidths');

    // BONUS: Colspan distribution DISABLED - causes table overflow
    // Colspan cells will be handled by width scaling instead



    // STEP 2: Calculate initial row heights
    var rowHeights = _calculateRowHeights(measurements, numRows, numCols, colWidths);
    
    print('Initial row heights: $rowHeights');

    // STEP 3: Scale width if needed
    final totalWidth = colWidths.fold(0.0, (a, b) => a + b);
    final availableWidth = targetWidth - (numCols + 1) * widget.borderWidth;
    
    if (totalWidth > availableWidth) {
      final scale = availableWidth / totalWidth;
      colWidths = colWidths.map((w) => w * scale).toList();
      print('📏 Width scaled: ${totalWidth.toStringAsFixed(1)}px → ${(totalWidth * scale).toStringAsFixed(1)}px');
      
      // Remeasure heights after width scaling
      print('🔄 Remeasuring heights after width scaling...');
      rowHeights = _remeasureHeightsAfterWidthScale(measurements, numRows, numCols, colWidths);
      print('Heights after remeasure: $rowHeights');
    }

    // FIX #4: Pre-calculate positions with spacing/borders
    print('\n=== Calculating positions (FIX #4) ===');
    
    final colPositions = List.filled(numCols, 0.0);
    final rowPositions = List.filled(numRows, 0.0);

    // Column positions (X)
    double x = widget.borderWidth;
    for (int c = 0; c < numCols; c++) {
      colPositions[c] = x;
      x += colWidths[c] + widget.borderWidth;
    }

    // Row positions (Y)
    double y = widget.borderWidth;
    for (int r = 0; r < numRows; r++) {
      rowPositions[r] = y;
      y += rowHeights[r] + widget.borderWidth;
    }

    print('Column positions: $colPositions');
    print('Row positions: $rowPositions');

    // Calculate final total dimensions
    // x already includes all columns + all borders (including right border)
    final finalTotalWidth = x;  // ไม่บวก +1! x = borderWidth + sum(colWidths) + numCols*borderWidth
    final finalTotalHeight = y;

    return NormalizedTableData(
      colWidths: colWidths,
      rowHeights: rowHeights,
      colPositions: colPositions,
      rowPositions: rowPositions,
      totalWidth: finalTotalWidth,
      totalHeight: finalTotalHeight,
    );
  }

  /// FIX #10: Normalize row heights to ensure consistency
  List<double> _normalizeRowHeights(List<double> heights) {
    if (heights.isEmpty) return heights;
    
    print('\n=== FIX #10: Normalizing Row Heights ===');
    print('Before: $heights');
    
    // Step 1: Apply min/max constraints
    var normalized = heights.map((h) => h.clamp(20.0, 300.0)).toList();
    
    // Step 2: Smoothing DISABLED - causes text clipping
    // Keep original heights to ensure text fits properly
    
    print('After: $normalized');
    return normalized;
  }

  List<double> _calculateRowHeights(
    List<List<CellMeasurement>> measurements,
    int numRows,
    int numCols,
    List<double> colWidths,
  ) {
    final initialHeights = List.filled(numRows, 20.0);
    
    for (int r = 0; r < numRows; r++) {
      for (int c = 0; c < numCols; c++) {
        final m = measurements[r][c];
        if (!m.isOccupied && m.rowspan == 1) {
          if (m.height > initialHeights[r]) {
            initialHeights[r] = m.height;
          }
        }
      }
    }

    final rowspanCells = <Map<String, dynamic>>[];
    for (int r = 0; r < numRows; r++) {
      for (int c = 0; c < numCols; c++) {
        final m = measurements[r][c];
        if (!m.isOccupied && m.rowspan > 1) {
          rowspanCells.add({'row': r, 'col': c, 'measurement': m});
        }
      }
    }

    rowspanCells.sort((a, b) {
      final heightA = (a['measurement'] as CellMeasurement).height;
      final heightB = (b['measurement'] as CellMeasurement).height;
      return heightB.compareTo(heightA);
    });

    final rowHeights = List<double>.from(initialHeights);

    // FIX #5: Use EQUAL distribution instead of proportional
    for (final cellInfo in rowspanCells) {
      final r = cellInfo['row'] as int;
      final m = cellInfo['measurement'] as CellMeasurement;

      double currentTotal = 0;
      for (int i = 0; i < m.rowspan && r + i < numRows; i++) {
        currentTotal += rowHeights[r + i];
        if (i > 0) currentTotal += widget.borderWidth;
      }

      if (m.height > currentTotal) {
        final deficit = m.height - currentTotal;
        
        // ✅ FIX #5: Distribute deficit EQUALLY across all rows in rowspan
        final equalShare = deficit / m.rowspan;
        
        print('  Rowspan cell [$r] needs ${deficit.toStringAsFixed(1)}px more → +${equalShare.toStringAsFixed(1)}px per row');
        
        for (int i = 0; i < m.rowspan && r + i < numRows; i++) {
          final rowIndex = r + i;
          final oldHeight = rowHeights[rowIndex];
          rowHeights[rowIndex] += equalShare;
          print('    Row $rowIndex: ${oldHeight.toStringAsFixed(1)}px → ${rowHeights[rowIndex].toStringAsFixed(1)}px');
        }
      }
    }

    // FIX #10: Normalize heights before returning
    return _normalizeRowHeights(rowHeights);
  }

  List<double> _remeasureHeightsAfterWidthScale(
    List<List<CellMeasurement>> measurements,
    int numRows,
    int numCols,
    List<double> scaledColWidths,
  ) {
    final newHeights = List.filled(numRows, 20.0);
    
    for (int r = 0; r < numRows; r++) {
      for (int c = 0; c < numCols; c++) {
        final m = measurements[r][c];
        if (!m.isOccupied && m.rowspan == 1) {
          double estimatedHeight = m.height;
          
          double newCellWidth = 0;
          for (int i = 0; i < m.colspan && c + i < numCols; i++) {
            newCellWidth += scaledColWidths[c + i];
            if (i > 0) newCellWidth += widget.borderWidth;
          }
          
          double originalCellWidth = m.width;
          if (newCellWidth < originalCellWidth * 0.95) {
            double ratio = originalCellWidth / newCellWidth;
            estimatedHeight = m.height * (1.0 + (ratio - 1.0) * 0.5);
          }
          
          if (estimatedHeight > newHeights[r]) {
            newHeights[r] = estimatedHeight;
          }
        }
      }
    }

    final rowspanCells = <Map<String, dynamic>>[];
    for (int r = 0; r < numRows; r++) {
      for (int c = 0; c < numCols; c++) {
        final m = measurements[r][c];
        if (!m.isOccupied && m.rowspan > 1) {
          rowspanCells.add({'row': r, 'col': c, 'measurement': m});
        }
      }
    }

    rowspanCells.sort((a, b) {
      final heightA = (a['measurement'] as CellMeasurement).height;
      final heightB = (b['measurement'] as CellMeasurement).height;
      return heightB.compareTo(heightA);
    });

    // FIX #5: Use EQUAL distribution (same as _calculateRowHeights)
    for (final cellInfo in rowspanCells) {
      final r = cellInfo['row'] as int;
      final m = cellInfo['measurement'] as CellMeasurement;

      double currentTotal = 0;
      for (int i = 0; i < m.rowspan && r + i < numRows; i++) {
        currentTotal += newHeights[r + i];
        if (i > 0) currentTotal += widget.borderWidth;
      }

      if (m.height > currentTotal) {
        final deficit = m.height - currentTotal;
        
        // ✅ FIX #5: Equal distribution
        final equalShare = deficit / m.rowspan;
        
        for (int i = 0; i < m.rowspan && r + i < numRows; i++) {
          newHeights[r + i] += equalShare;
        }
      }
    }

    // FIX #10: Normalize heights before returning
    return _normalizeRowHeights(newHeights);
  }

  Widget _buildPass2() {
    if (_measurements == null || _normalizedData == null) {
      return SizedBox();
    }

    print('\n=== BUILDING PASS 2 ===');
    print('Using normalized data:');
    print('  Total: ${_normalizedData!.totalWidth} × ${_normalizedData!.totalHeight}');

    return LayoutBuilder(
      builder: (context, constraints) {
        if (_measurements == null) {
          return SizedBox();
        }
        
        // ใช้ widget.maxWidth ที่ส่งเข้ามา ไม่ใช่ totalWidth!
        final parentWidth = constraints.maxWidth.isFinite 
            ? constraints.maxWidth 
            : widget.maxWidth;  // ใช้ maxWidth ที่ได้รับจาก parent!
        
        print('📐 Render: parent=${parentWidth.toStringAsFixed(1)}px, table=${_normalizedData!.totalWidth.toStringAsFixed(1)}px');
        
        // ถ้า parent ให้พื้นที่น้อยกว่า → rescale table ให้พอดี!
        NormalizedTableData renderData = _normalizedData!;
        
        if (parentWidth < _normalizedData!.totalWidth) {
          // ใช้ cache ถ้า width เท่าเดิม!
          if (_lastRescaleWidth == parentWidth && _rescaledData != null) {
            renderData = _rescaledData!;
          } else {
            print('🔄 Rescaling: ${_normalizedData!.totalWidth.toStringAsFixed(1)}px → ${parentWidth.toStringAsFixed(1)}px');
            
            final numRows = _measurements!.length;
            final numCols = _measurements![0].length;
            renderData = _normalizeTableDataWithWidth(_measurements!, numRows, numCols, parentWidth);
            
            // Cache ไว้!
            _lastRescaleWidth = parentWidth;
            _rescaledData = renderData;
          }
        }

        final numRows = _measurements!.length;
        final numCols = _measurements![0].length;

        final widgets = <Widget>[];

        for (int r = 0; r < numRows; r++) {
          final y = renderData.rowPositions[r];

          for (int c = 0; c < numCols; c++) {
            final m = _measurements![r][c];
            if (m.isOccupied) continue;

            final x = renderData.colPositions[c];

            double cellWidth = 0;
            for (int i = 0; i < m.colspan && c + i < numCols; i++) {
              cellWidth += renderData.colWidths[c + i];
              if (i > 0) cellWidth += widget.borderWidth;
            }

            double cellHeight = 0;
            for (int i = 0; i < m.rowspan && r + i < numRows; i++) {
              cellHeight += renderData.rowHeights[r + i];
              if (i > 0) cellHeight += widget.borderWidth;
            }

            final cellConfig = _getCellConfig(r, c);
            if (cellConfig == null) continue;

            widgets.add(
              Positioned(
                left: x,
                top: y,
                child: RepaintBoundary(
                  child: ClipRect(
                    child: Container(
                      width: cellWidth,
                      height: cellHeight,
                      color: _parseColor(cellConfig['background'] as String?),
                      child: _buildCellContent(cellConfig, isPass1: false),
                    ),
                  ),
                ),
              ),
            );
          }
        }
        
        // เพิ่ม buffer 5px เพื่อป้องกันขอบขวาถูกตัด
        final actualWidth = renderData.totalWidth;  // ใช้ขนาดจริงจาก normalized data
        print('🎯 SizedBox width = $actualWidth (from totalWidth=${renderData.totalWidth})');
        
        return SizedBox(
          width: actualWidth,
          height: renderData.totalHeight,
          child: CustomPaint(
            painter: _TableGridPainter(
              colWidths: renderData.colWidths,
              rowHeights: renderData.rowHeights,
              colPositions: renderData.colPositions,  // เพิ่ม!
              rowPositions: renderData.rowPositions,  // เพิ่ม!
              borderWidth: widget.borderWidth,
              borderColor: widget.borderColor,
              measurements: _measurements!,
            ),
            child: Stack(
              clipBehavior: Clip.none,  // สำคัญ! ไม่ clip!
              children: [
                // SizedBox เปล่าเพื่อบอก size ให้ Stack!
                SizedBox(
                  width: renderData.totalWidth,
                  height: renderData.totalHeight,
                ),
                ...widgets,
              ],
            ),
          ),
        );
      },
    );
  }

  Map<String, dynamic>? _getCellConfig(int targetRow, int targetCol) {
    final occupiedCells = <String>{};

    for (int r = 0; r < widget.rows.length; r++) {
      final cells = widget.rows[r]['cells'] as List<dynamic>? ?? [];
      int currentCol = 0;

      for (int c = 0; c < cells.length; c++) {
        while (occupiedCells.contains('$r-$currentCol')) {
          currentCol++;
        }

        if (r == targetRow && currentCol == targetCol) {
          return cells[c] as Map<String, dynamic>;
        }

        final cell = cells[c];
        final colspan = cell['colspan'] as int? ?? 1;
        final rowspan = cell['rowspan'] as int? ?? 1;

        for (int dr = 0; dr < rowspan; dr++) {
          for (int dc = 0; dc < colspan; dc++) {
            occupiedCells.add('${r + dr}-${currentCol + dc}');
          }
        }

        currentCol += colspan;
      }
    }

    return null;
  }

  List<List<bool>> _buildCellGrid() {
    if (widget.rows.isEmpty) return [];

    final occupiedCells = <String>{};
    int maxCols = 0;

    for (int r = 0; r < widget.rows.length; r++) {
      final cells = widget.rows[r]['cells'] as List<dynamic>? ?? [];
      int currentCol = 0;

      for (int c = 0; c < cells.length; c++) {
        while (occupiedCells.contains('$r-$currentCol')) {
          currentCol++;
        }

        final cell = cells[c];
        final colspan = cell['colspan'] as int? ?? 1;
        final rowspan = cell['rowspan'] as int? ?? 1;

        for (int dr = 0; dr < rowspan; dr++) {
          for (int dc = 0; dc < colspan; dc++) {
            occupiedCells.add('${r + dr}-${currentCol + dc}');
          }
        }

        currentCol += colspan;
        if (currentCol > maxCols) maxCols = currentCol;
      }
    }

    return List.generate(
      widget.rows.length,
      (r) => List.filled(maxCols, false),
    );
  }

  Widget _buildCellContent(Map<String, dynamic> config,
      {required bool isPass1}) {
    final type = config['type'] as String? ?? 'text';
    final padding = isPass1 ? (config['padding'] as double? ?? 8.0) : 4.0;

    Widget content;

    switch (type) {
      case 'text':
        content = _buildTextCell(config);
        break;
      case 'input':
      case 'text-input':
        content = _buildInputCell(config);
        break;
      case 'checkbox':
        content = _buildCheckboxCell(config);
        break;
      case 'dropdown':
        content = _buildDropdownCell(config);
        break;
      case 'date':
        content = _buildDateCell(config);
        break;
      case 'diagonal':
        content = _buildDiagonalCell(config);
        break;
      default:
        content = SizedBox();
    }

    return Padding(
      padding: EdgeInsets.all(padding),
      child: content,
    );
  }

  Widget _buildTextCell(Map<String, dynamic> config) {
    final value = config['value']?.toString() ?? '';
    final textAlign = _parseTextAlign(config['textAlign'] as String?);
    final fontWeight =
        config['fontWeight'] == 'bold' ? FontWeight.bold : FontWeight.normal;
    final fontSize = (config['fontSize'] as num?)?.toDouble() ?? 12.0;

    return Text(
      value,
      textAlign: textAlign,
      style: TextStyle(fontSize: fontSize, fontWeight: fontWeight),
      maxLines: null,
      softWrap: true,
      overflow: TextOverflow.clip,
    );
  }

  Widget _buildInputCell(Map<String, dynamic> config) {
    final key = config['key'] as String?;
    if (key == null) return SizedBox();

    final controller = _controllers[key];
    if (controller == null) return SizedBox();

    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          width: constraints.maxWidth,  // บังคับ width ให้เท่า cell!
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 2),  // ลด padding
              border: UnderlineInputBorder(),
              hintText: config['placeholder'] as String?,
              hintStyle: TextStyle(fontSize: 10, color: Colors.grey.shade400),  // hint เล็กลงและจางลง
            ),
            style: TextStyle(fontSize: 11),
            maxLines: null,
            onChanged: (v) => widget.onChanged(key, v),
          ),
        );
      },
    );
  }

  Widget _buildCheckboxCell(Map<String, dynamic> config) {
    final key = config['key'] as String?;
    if (key == null) return SizedBox();

    return SizedBox(
      height: 20,
      width: 20,
      child: Checkbox(
        value: widget.data[key] as bool? ?? false,
        onChanged: (v) => widget.onChanged(key, v ?? false),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildDropdownCell(Map<String, dynamic> config) {
    final key = config['key'] as String?;
    final options = config['options'] as List<dynamic>? ?? [];
    if (key == null) return SizedBox();

    return DropdownButton<String>(
      value: widget.data[key]?.toString(),
      isExpanded: true,
      isDense: true,
      underline: Container(height: 1, color: Colors.grey),
      items: options
          .map((opt) => DropdownMenuItem(
                value: opt.toString(),
                child: Text(opt.toString(), style: TextStyle(fontSize: 11)),
              ))
          .toList(),
      onChanged: (v) => widget.onChanged(key, v),
    );
  }

  Widget _buildDateCell(Map<String, dynamic> config) {
    final key = config['key'] as String?;
    if (key == null) return SizedBox();

    return Builder(
      builder: (context) => InkWell(
        onTap: () async {
          final date = await showDatePicker(
            context: context,
            initialDate: DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (date != null) {
            widget.onChanged(key, '${date.day}/${date.month}/${date.year}');
          }
        },
        child: Text(
          widget.data[key]?.toString() ?? 'เลือกวันที่',
          style: TextStyle(fontSize: 11, decoration: TextDecoration.underline),
        ),
      ),
    );
  }

  Widget _buildDiagonalCell(Map<String, dynamic> config) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 100.0;
        final h = constraints.maxHeight.isFinite ? constraints.maxHeight : 50.0;

        return SizedBox(
          width: w,
          height: h,
          child: CustomPaint(
            painter: _DiagonalPainter(Colors.black),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: Text(
                    config['topLeft'] as String? ?? '',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Text(
                    config['bottomRight'] as String? ?? '',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color? _parseColor(String? colorStr) {
    if (colorStr == null) return null;
    try {
      final hex = colorStr.replaceAll('#', '');
      if (hex.length == 6) return Color(int.parse('FF$hex', radix: 16));
    } catch (e) {}
    return null;
  }

  TextAlign _parseTextAlign(String? align) {
    switch (align) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      default:
        return TextAlign.left;
    }
  }
}

class _DiagonalPainter extends CustomPainter {
  final Color color;
  _DiagonalPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, 0), Offset(size.width, size.height), paint);
  }

  @override
  bool shouldRepaint(_) => false;
}

class _TableGridPainter extends CustomPainter {
  final List<double> colWidths;
  final List<double> rowHeights;
  final List<double> colPositions;  // เพิ่ม!
  final List<double> rowPositions;  // เพิ่ม!
  final double borderWidth;
  final Color borderColor;
  final List<List<CellMeasurement>> measurements;

  _TableGridPainter({
    required this.colWidths,
    required this.rowHeights,
    required this.colPositions,  // เพิ่ม!
    required this.rowPositions,  // เพิ่ม!
    required this.borderWidth,
    required this.borderColor,
    required this.measurements,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // วาดพื้นหลังสีขาว
    final bgPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawRect(Offset.zero & size, bgPaint);
    
    // วาดเส้นตาราง
    final paint = Paint()
      ..color = borderColor
      ..strokeWidth = borderWidth
      ..style = PaintingStyle.stroke;

    final numRows = rowHeights.length;
    final numCols = colWidths.length;

    final verticalLines = <int, Set<int>>{};
    final horizontalLines = <int, Set<int>>{};

    for (int col = 0; col <= numCols; col++) {
      verticalLines[col] = {};
      for (int row = 0; row <= numRows; row++) {
        verticalLines[col]!.add(row);
      }
    }

    for (int row = 0; row <= numRows; row++) {
      horizontalLines[row] = {};
      for (int col = 0; col <= numCols; col++) {
        horizontalLines[row]!.add(col);
      }
    }

    for (int r = 0; r < numRows; r++) {
      for (int c = 0; c < numCols; c++) {
        final m = measurements[r][c];
        if (!m.isOccupied && (m.colspan > 1 || m.rowspan > 1)) {
          if (m.colspan > 1) {
            for (int dc = 1; dc < m.colspan; dc++) {
              final lineCol = c + dc;
              for (int dr = 0; dr < m.rowspan; dr++) {
                verticalLines[lineCol]?.remove(r + dr);
              }
            }
          }

          if (m.rowspan > 1) {
            for (int dr = 1; dr < m.rowspan; dr++) {
              final lineRow = r + dr;
              for (int dc = 0; dc < m.colspan; dc++) {
                horizontalLines[lineRow]?.remove(c + dc);
              }
            }
          }
        }
      }
    }

    for (int col = 0; col <= numCols; col++) {
      // ใช้ colPositions ที่คำนวณไว้แล้ว!
      double x;
      if (col == 0) {
        x = borderWidth / 2;  // ขอบซ้ายสุด
      } else if (col >= numCols) {
        // ขอบขวาสุด = ตำแหน่ง column สุดท้าย + ความกว้าง + borderWidth
        x = colPositions[numCols - 1] + colWidths[numCols - 1] + borderWidth / 2;
      } else {
        x = colPositions[col] - borderWidth / 2;  // ขอบระหว่าง column
      }

      final rowsToDrawVerticalLine = verticalLines[col]!.toList()..sort();
      if (rowsToDrawVerticalLine.isEmpty) continue;

      int segmentStart = rowsToDrawVerticalLine.first;

      for (int i = 0; i < rowsToDrawVerticalLine.length; i++) {
        final currentRow = rowsToDrawVerticalLine[i];
        final nextRow = i + 1 < rowsToDrawVerticalLine.length
            ? rowsToDrawVerticalLine[i + 1]
            : null;

        if (nextRow == null || nextRow != currentRow + 1) {
          // ใช้ rowPositions ที่คำนวณไว้แล้ว!
          double startY;
          if (segmentStart == 0) {
            startY = borderWidth / 2;
          } else if (segmentStart >= numRows) {
            // ขอบล่างสุด
            startY = rowPositions[numRows - 1] + rowHeights[numRows - 1] + borderWidth / 2;
          } else {
            startY = rowPositions[segmentStart] - borderWidth / 2;
          }

          double endY;
          if (currentRow >= numRows) {
            // ขอบล่างสุด
            endY = rowPositions[numRows - 1] + rowHeights[numRows - 1] + borderWidth / 2;
          } else if (currentRow == numRows - 1) {
            // แถวสุดท้าย
            endY = rowPositions[currentRow] + rowHeights[currentRow] + borderWidth / 2;
          } else {
            // แถวกลาง
            endY = rowPositions[currentRow + 1] - borderWidth / 2;
          }

          canvas.drawLine(
            Offset(x, startY),
            Offset(x, endY),
            paint,
          );

          if (nextRow != null) {
            segmentStart = nextRow;
          }
        }
      }
    }

    for (int row = 0; row <= numRows; row++) {
      // ใช้ rowPositions ที่คำนวณไว้แล้ว!
      double y;
      if (row == 0) {
        y = borderWidth / 2;
      } else if (row >= numRows) {
        y = rowPositions[numRows - 1] + rowHeights[numRows - 1] + borderWidth / 2;
      } else {
        y = rowPositions[row] - borderWidth / 2;
      }

      final colsToDrawHorizontalLine = horizontalLines[row]!.toList()..sort();
      if (colsToDrawHorizontalLine.isEmpty) continue;

      int segmentStart = colsToDrawHorizontalLine.first;

      for (int i = 0; i < colsToDrawHorizontalLine.length; i++) {
        final currentCol = colsToDrawHorizontalLine[i];
        final nextCol = i + 1 < colsToDrawHorizontalLine.length
            ? colsToDrawHorizontalLine[i + 1]
            : null;

        if (nextCol == null || nextCol != currentCol + 1) {
          // ใช้ colPositions ที่คำนวณไว้แล้ว!
          double startX;
          if (segmentStart == 0) {
            startX = borderWidth / 2;
          } else if (segmentStart >= numCols) {
            // ขอบขวาสุด
            startX = colPositions[numCols - 1] + colWidths[numCols - 1] + borderWidth / 2;
          } else {
            startX = colPositions[segmentStart] - borderWidth / 2;
          }

          double endX;
          if (currentCol >= numCols) {
            // ขอบขวาสุด
            endX = colPositions[numCols - 1] + colWidths[numCols - 1] + borderWidth / 2;
          } else if (currentCol == numCols - 1) {
            // column สุดท้าย
            endX = colPositions[currentCol] + colWidths[currentCol] + borderWidth / 2;
          } else {
            // column กลาง
            endX = colPositions[currentCol + 1] - borderWidth / 2;
          }

          canvas.drawLine(
            Offset(startX, y),
            Offset(endX, y),
            paint,
          );

          if (nextCol != null) {
            segmentStart = nextCol;
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_TableGridPainter old) {
    return colWidths != old.colWidths ||
        rowHeights != old.rowHeights ||
        borderWidth != old.borderWidth ||
        borderColor != old.borderColor ||
        measurements != old.measurements;
  }
}