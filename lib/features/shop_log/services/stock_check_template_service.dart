import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import '../models/stock_check_template.dart';

class StockCheckTemplateService {
  static String _cacheKeyFor(WorkLogType type) =>
      'stock_check_template_${type.apiKey}_v1_cache';
  final PosApiService _api;
  StockCheckTemplateService({PosApiService? api})
      : _api = api ?? PosApiService();

  Future<StockCheckTemplate> load(
      {WorkLogType type = WorkLogType.stockCheck}) async {
    final cacheKey = _cacheKeyFor(type);
    try {
      final data = await _api.getStockCheckTemplate(type: type.apiKey);
      final template =
          StockCheckTemplate.fromJson(Map<String, dynamic>.from(data));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cacheKey, jsonEncode(template.toJson()));
      return template;
    } catch (_) {
      final cached =
          (await SharedPreferences.getInstance()).getString(cacheKey);
      if (cached != null) {
        return StockCheckTemplate.fromJson(jsonDecode(cached));
      }
      return StockCheckTemplate.fallbackFor(type);
    }
  }

  Future<StockCheckTemplate> save(StockCheckTemplate template,
      {WorkLogType type = WorkLogType.stockCheck}) async {
    final cacheKey = _cacheKeyFor(type);
    final data = await _api.saveStockCheckTemplate(
        template.revision, template.items.map((e) => e.toJson()).toList(),
        type: type.apiKey);
    final saved = StockCheckTemplate.fromJson(Map<String, dynamic>.from(data));
    await (await SharedPreferences.getInstance())
        .setString(cacheKey, jsonEncode(saved.toJson()));
    return saved;
  }
}
