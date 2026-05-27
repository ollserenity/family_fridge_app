import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:family_fridge_app/services/product_category_classifier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    const modelJson = 'assets/ml/product_category_model.json';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
      final key = utf8.decode(message!.buffer.asUint8List());
      if (key != modelJson) {
        return null;
      }
      final file = File('assets/ml/product_category_model.json');
      final bytes = await file.readAsBytes();
      return ByteData.view(bytes.buffer);
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
  });

  test('feature vectors match sklearn export', () async {
    final vectorsFile = File('ml/category_classifier/output/flutter_feature_vectors.json');
    final expectedMap =
        jsonDecode(await vectorsFile.readAsString()) as Map<String, dynamic>;
    final classifier = ProductCategoryClassifier.instance;
    await classifier.ensureLoaded();

    for (final entry in expectedMap.entries) {
      final expected = entry.value as Map<String, dynamic>;
      final actual = classifier.buildFeaturesForTest(entry.key);
      final expectedFeatures = {
        for (final item in expected['features'] as List<dynamic>)
          (item['index'] as num).toInt(): (item['value'] as num).toDouble(),
      };

      expect(actual.length, expectedFeatures.length, reason: entry.key);
      for (final feature in expectedFeatures.entries) {
        expect(
          actual[feature.key],
          closeTo(feature.value, 0.0001),
          reason: '${entry.key} index ${feature.key}',
        );
      }
    }
  });

  test('predicts known samples close to golden', () async {
    final goldenFile = File('ml/category_classifier/output/flutter_golden.json');
    final golden = jsonDecode(await goldenFile.readAsString()) as Map<String, dynamic>;
    final classifier = ProductCategoryClassifier.instance;

    for (final entry in golden.entries) {
      final expected = entry.value as Map<String, dynamic>;
      final prediction = await classifier.predict(entry.key);
      expect(prediction, isNotNull, reason: entry.key);
      expect(prediction!.category, expected['label'], reason: entry.key);
    }
  });
}
