// modal_sheet_util.dart
import 'package:flutter/material.dart';
import 'package:refuge_next/src/datasource/models/cirno/promote_property.dart';
import 'package:refuge_next/src/funcs/toast.dart';
import 'package:refuge_next/src/network/cirno/cirno_api.dart';
import 'package:wolt_modal_sheet/wolt_modal_sheet.dart';

import '../../network/graphql/promote.dart';
import '../../network/graphql/luminalia.dart';
import 'luminalia_rewards.dart';

class UseCaseOption {
  final String title;
  bool isSelected;

  UseCaseOption({
    required this.title,
    this.isSelected = false,
  });
}

class ModalSheetUtil {
  static Future<List<String>?> showUseCaseSelector(BuildContext context) async {
    final showCalendar = luminaliaSeason(DateTime.now());
    late final List<PromotionCode> promotions;
    var loadFailed = false;
    try {
      promotions = await CirnoApiClient().getAllPromotionCodes();
    } catch (_) {
      promotions = [];
      loadFailed = true;
    }
    if (!context.mounted) return null;
    final options =
        promotions.map((p) => UseCaseOption(title: p.chineseTitle)).toList();

    return await WoltModalSheet.show<List<String>?>(
      context: context,
      pageListBuilder: (context) {
        return [
          WoltModalSheetPage(
            navBarHeight: 50,
            pageTitle: const Padding(
                padding: EdgeInsets.only(left: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('礼物兑换',
                        style: TextStyle(
                            fontSize: 25, fontWeight: FontWeight.bold)),
                    Text('请选择要领取的奖励',
                        style: TextStyle(fontSize: 15, color: Colors.grey)),
                  ],
                )),
            trailingNavBarWidget: Container(
              height: 38,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.2), // 设置背景颜色
                shape: BoxShape.circle, // 设置形状为圆形
              ),
              child: IconButton(
                padding: const EdgeInsets.all(5),
                icon: const Icon(Icons.close, size: 22),
                onPressed: Navigator.of(context).pop,
              ),
            ),
            child: StatefulBuilder(
              builder: (context, setState) {
                return Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),
                      if (showCalendar) const LuminaliaRewards(),
                      if (loadFailed) const Text("兑换码列表暂时无法加载"),
                      ..._buildCheckboxList(options, setState),
                      const SizedBox(height: 24),
                      if (options.isNotEmpty)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: options.any((option) => option.isSelected)
                              ? () async {
                                  final selectedOptions = options
                                      .where((option) => option.isSelected)
                                      .map((option) => option.title)
                                      .toList();

                                  for (var i = 0; i < options.length; i++) {
                                    if (options[i].isSelected) {
                                      final response = await PromoteReq(
                                              code: promotions[i].code,
                                              id: promotions[i].promo)
                                          .execute();

                                      if (response!.data.promotionalCode
                                          .validate.isValid) {
                                        showToast(
                                            message:
                                                "奖励: ${promotions[i].chineseTitle}领取成功~");
                                        continue;
                                      }
                                      showToast(
                                          message: response.data.promotionalCode
                                              .validate.error);
                                    }
                                  }
                                  if (context.mounted) {
                                    Navigator.pop(context, selectedOptions);
                                  }
                                }
                              : null,
                          child: const Text("点击领取!"),
                        ),
                      const SizedBox(height: 16),
                    ],
                  ),
                );
              },
            ),
          ),
        ];
      },
    );
  }

  static List<Widget> _buildCheckboxList(
      List<UseCaseOption> options, StateSetter setState) {
    return List.generate(
      options.length,
      (index) => Column(
        children: [
          CheckboxListTile(
            title: Text(options[index].title),
            value: options[index].isSelected,
            onChanged: (bool? value) {
              setState(() {
                options[index].isSelected = value ?? false;
              });
            },
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
          if (index < options.length - 1) const Divider(),
        ],
      ),
    );
  }
}
