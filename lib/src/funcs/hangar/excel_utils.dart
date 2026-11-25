import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:refuge_next/src/datasource/models/hangar.dart';
import 'package:intl/intl.dart';
import 'package:refuge_next/src/funcs/toast.dart';
import 'package:refuge_next/src/repo/translation.dart';

import '../../repo/ship_alias.dart';

Future<void> _saveWorkbook(String title, Excel Function() buildWorkbook) async {
  try {
    final bytes = buildWorkbook().encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('未能生成 Excel 文件');
    }

    final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final destination = await FilePicker.saveFile(
      dialogTitle: '保存$title',
      fileName: '${title}_$date.xlsx',
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      bytes: Uint8List.fromList(bytes),
    );
    if (destination != null) {
      showToast(message: '$title已保存');
    }
  } catch (error) {
    showAlert(message: '导出$title失败：$error');
  }
}

Future<void> generateUpgradeHangarExcelTable(List<HangarItem> hangarItems, String userName) =>
    _saveWorkbook('CCU清单', () => _buildCcuWorkbook(hangarItems, userName));

Excel _buildCcuWorkbook(List<HangarItem> hangarItems, String userName) {
  var excel = Excel.createExcel();
  Sheet sheet = excel['Sheet1'];
  sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('Q1'));

  // 设置标题行的样式 (可选)
  CellStyle titleStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 14,
    horizontalAlign: HorizontalAlign.Center, // 居中对齐
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  final String currentDate = DateFormat('yyyy.MM.dd').format(DateTime.now());

  sheet.updateCell(CellIndex.indexByString('A1'), TextCellValue('$userName的机库内CCU一览表 (更新时间: $currentDate)   Powered by 星河避难所Next'), cellStyle: titleStyle);


  // 设置表头
  List<String> headers = [
    '数量', '物品名', '起始船(中)', '起始船(英)', '终点船(中)', '终点船(英)',
    '入库时间', '机库所在页', '可礼物', '可融', '内含',
    '起始价格(\$)', '终点价格(\$)', '可融价值(\$)', '当前价值(\$)', '节约(\$)', '节约率(%)'
  ];

  // 设置表头样式 (可选)
  CellStyle headerStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  // 应用表头样式到所有表头单元格
  for (int i = 0; i < headers.length; i++) {
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: 1, columnIndex: i), TextCellValue(headers[i]), cellStyle: headerStyle);
  }

  // 设置数据行样式 (可选)
  CellStyle dataStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );
  int colIndex = 0;
  int rowIndex = 2; // 从第二行开始写入数据

  writeUpgradeInfoByHangarItems(sheet, hangarItems, rowIndex, colIndex, dataStyle);

  return excel;
}



Future<void> generateGeneralExcelTable(List<HangarItem> hangarItems, String userName) =>
    _saveWorkbook('完整机库', () => _buildHangarWorkbook(hangarItems, userName));

Excel _buildHangarWorkbook(List<HangarItem> hangarItems, String userName) {
  var excel = Excel.createExcel();
  Sheet sheet = excel['Sheet1'];
  sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('P1'));

  // 设置标题行的样式 (可选)
  CellStyle titleStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 14,
    horizontalAlign: HorizontalAlign.Center, // 居中对齐
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  final String currentDate = DateFormat('yyyy.MM.dd').format(DateTime.now());

  sheet.updateCell(CellIndex.indexByString('A1'), TextCellValue('$userName的机库内物品一览表 (更新时间: $currentDate)   Powered by 星河避难所Next'), cellStyle: titleStyle);


  // 设置表头
  List<String> headers = [
    '数量', '物品id列表', '物品名(中)', '物品名(英)', '入库时间', '机库所在页', '可礼物', '可融', '内含', '状态', '保险', '是否升级', '也包含', '可融价值(\$)', '当前价值(\$)', '节约(\$)', '节约率(%)'
  ];

  // 设置表头样式 (可选)
  CellStyle headerStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  // 应用表头样式到所有表头单元格
  for (int i = 0; i < headers.length; i++) {
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: 1, columnIndex: i), TextCellValue(headers[i]), cellStyle: headerStyle);
  }

  // 设置数据行样式 (可选)
  CellStyle dataStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );
  int colIndex = 0;
  int rowIndex = 2; // 从第二行开始写入数据

  writeHangarInfoByHangarItems(sheet, hangarItems, rowIndex, colIndex, dataStyle);

  return excel;
}


void writeHangarInfoByHangarItems(Sheet sheet, List<HangarItem> hangarItems, int rowIndex, int colIndex, CellStyle dataStyle) {
  int currentColIndex = colIndex;
  int currentRowIndex = rowIndex;
  for (var hangarItem in hangarItems) {
    currentColIndex = colIndex;
    final chineseName = hangarItem.chineseName ?? hangarItem.name;
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.number), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.idList.join(",")), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(chineseName), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.name), cellStyle: dataStyle);

    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.date.toString()), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.page), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canGit), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canReclaim), cellStyle: dataStyle);

    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.items.map(
      (item) => item.chineseTitle ?? item.title).join(",")
    ), cellStyle: dataStyle);

    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.status), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.insurance), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.isUpgrade), cellStyle: dataStyle);


    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue((hangarItem.chineseAlsoContains ?? hangarItem.alsoContains).split("#").join(",")), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.price ~/ 100), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.currentPrice ~/ 100), cellStyle: dataStyle);
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue((hangarItem.currentPrice - hangarItem.price) ~/ 100), cellStyle: dataStyle);
    if (hangarItem.currentPrice != 0) {
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue("-${((hangarItem.currentPrice - hangarItem.price) / (hangarItem.currentPrice) * 100).toInt()}%"), cellStyle: dataStyle);
    } else {
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue("-"), cellStyle: dataStyle);
    }

    currentRowIndex++;
  }

}




void writeUpgradeInfoByHangarItems(Sheet sheet, List<HangarItem> hangarItems, int rowIndex, int colIndex, CellStyle dataStyle) {
  int currentColIndex = colIndex;
  int currentRowIndex = rowIndex;
  for (var hangarItem in hangarItems) {
    currentColIndex = colIndex;
    if (hangarItem.isUpgrade) {
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.number), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.chineseName ?? hangarItem.name), cellStyle: dataStyle);
      if (hangarItem.fromShip != null) {
        if (hangarItem.fromShip!.chineseName != null) {
          sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.fromShip!.chineseName!), cellStyle: dataStyle);
        } else {
          sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
        }
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.fromShip!.name), cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
      }
      if (hangarItem.toShip != null) {
        if (hangarItem.toShip!.chineseName != null) {
          sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.toShip!.chineseName!), cellStyle: dataStyle);
        } else {
          sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
        }
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.toShip!.name), cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(''), cellStyle: dataStyle);
      }

      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.date.toString()), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.page), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canGit), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canReclaim), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.alsoContains), cellStyle: dataStyle);
      // sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.insurance), cellStyle: dataStyle);

      if (hangarItem.fromShip != null) {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.fromShip!.getHighestSku() ~/ 100), cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(0), cellStyle: dataStyle);
      }
      if (hangarItem.toShip != null) {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.toShip!.getHighestSku() ~/ 100), cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(0), cellStyle: dataStyle);
      }
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.price ~/ 100), cellStyle: dataStyle);
      if (hangarItem.fromShip != null && hangarItem.toShip != null) {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue((hangarItem.toShip!.getHighestSku() - hangarItem.fromShip!.getHighestSku()) ~/ 100) , cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(0), cellStyle: dataStyle);
      }
      if (hangarItem.fromShip != null && hangarItem.toShip != null) {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue((hangarItem.toShip!.getHighestSku() - hangarItem.fromShip!.getHighestSku() - hangarItem.price) ~/ 100) , cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(0), cellStyle: dataStyle);
      }

      if (hangarItem.currentPrice != 0) {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue("-${((hangarItem.currentPrice - hangarItem.price) / (hangarItem.currentPrice) * 100).toInt()}%"), cellStyle: dataStyle);
      } else {
        sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue("-"), cellStyle: dataStyle);
      }
      currentRowIndex++;
    }
  }
}


Future<void> generateShipExcelTable(List<HangarItem> hangarItems, String userName) =>
    _saveWorkbook('舰船清单', () => _buildShipWorkbook(hangarItems, userName));

Excel _buildShipWorkbook(List<HangarItem> hangarItems, String userName) {
  var excel = Excel.createExcel();
  Sheet sheet = excel['Sheet1'];
  sheet.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('M1'));

  // 设置标题行的样式 (可选)
  CellStyle titleStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 14,
    horizontalAlign: HorizontalAlign.Center, // 居中对齐
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  final String currentDate = DateFormat('yyyy.MM.dd').format(DateTime.now());

  sheet.updateCell(CellIndex.indexByString('A1'), TextCellValue('$userName的机库内舰船一览表 (更新时间: $currentDate)   Powered by 星河避难所Next'), cellStyle: titleStyle);


  // 设置表头
  List<String> headers = [
    '数量', '舰船名(中)', '舰船名(英)', '入库时间', '机库所在页', '可礼物', '可融', '状态', '保险', '可融价值(\$)', '当前价值(\$)', '节约(\$)', '节约率(%)'
  ];

  // 设置表头样式 (可选)
  CellStyle headerStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
    bold: true,
  );

  // 应用表头样式到所有表头单元格
  for (int i = 0; i < headers.length; i++) {
    sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: 1, columnIndex: i), TextCellValue(headers[i]), cellStyle: headerStyle);
  }

  // 设置数据行样式 (可选)
  CellStyle dataStyle = CellStyle(
    fontFamily: getFontFamily(FontFamily.Calibri),
    fontSize: 10,
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );
  int colIndex = 0;
  int rowIndex = 2; // 从第二行开始写入数据

  writeShipInfoByHangarItems(sheet, hangarItems, rowIndex, colIndex, dataStyle);

  return excel;
}


String shipMapKey(String shipName, HangarItem hangarItem) {
  return "$shipName#${hangarItem.date}#${hangarItem.canGit}#${hangarItem.canReclaim}#${hangarItem.status}#${hangarItem.insurance}#${(hangarItem.currentPrice - hangarItem.price) / (hangarItem.currentPrice)}";
}

void writeShipInfoByHangarItems(Sheet sheet, List<HangarItem> hangarItems, int rowIndex, int colIndex, CellStyle dataStyle) {
  int currentColIndex = colIndex;
  int currentRowIndex = rowIndex;
  Map<String, int> shipCountMap = {};
  Map<String, HangarItem> shipMap = {};
  for (var hangarItem in hangarItems) {
    if (hangarItem.isUpgrade) {
      continue;
    }
    for (var item in hangarItem.items) {
      final ship = ShipAliasRepo().getShipAliasSync(item.title);
      if (ship != null) {
        shipCountMap[shipMapKey(ship.name, hangarItem)] =
            (shipCountMap[ship.name] ?? 0) + hangarItem.number;
        shipMap[shipMapKey(ship.name, hangarItem)] = hangarItem;
      }
    }
  }
  shipCountMap.forEach(
    (key, value) {
      currentColIndex = colIndex;
      final shipName = key.split("#")[0];
      final ship = ShipAliasRepo().getShipAliasSync(shipName)!;
      final hangarItem = shipMap[key]!;

      final shipChineseName = TranslationRepo().getTranslationSync(ship.name);
      final saveRate = (hangarItem.currentPrice - hangarItem.price) / (hangarItem.currentPrice);
      final originalPrice = ship.getHighestSku();
      final currentPrice = (originalPrice * (1 - saveRate)).toInt();

      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(value), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(shipChineseName), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(shipName), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.date), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(hangarItem.page), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canGit), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), BoolCellValue(hangarItem.canReclaim), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.status), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue(hangarItem.insurance), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(currentPrice ~/ 100), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue(originalPrice ~/ 100), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), IntCellValue((currentPrice - originalPrice) ~/ 100), cellStyle: dataStyle);
      sheet.updateCell(CellIndex.indexByColumnRow(rowIndex: currentRowIndex, columnIndex: currentColIndex++), TextCellValue("-${(saveRate * 100).toInt()}%"), cellStyle: dataStyle);

      currentRowIndex++;
    });
}
