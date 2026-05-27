import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CategoryPrediction {
  const CategoryPrediction({
    required this.category,
    required this.confidence,
  });

  final String category;
  final double confidence;
}

class ProductCategoryClassifier {
  ProductCategoryClassifier._();

  static final ProductCategoryClassifier instance = ProductCategoryClassifier._();

  static const String _assetPath = 'assets/ml/product_category_model.json';

  Future<void>? _loading;
  late List<String> _labels;
  late List<_VectorizerBlock> _vectorizers;
  late List<double> _intercept;
  late List<List<double>> _coef;

  Future<void> ensureLoaded() {
    return _loading ??= _load();
  }

  Future<CategoryPrediction?> predict(String productName) async {
    await ensureLoaded();
    final name = productName.trim();
    if (name.length < 2) {
      return null;
    }

    final features = _buildFeatures(name);
    if (features.isEmpty) {
      return null;
    }

    final scores = List<double>.generate(_labels.length, (classIndex) {
      var score = _intercept[classIndex];
      final weights = _coef[classIndex];
      for (final entry in features.entries) {
        score += entry.value * weights[entry.key];
      }
      return score;
    });

    final probabilities = _softmax(scores);
    var bestIndex = 0;
    for (var index = 1; index < probabilities.length; index++) {
      if (probabilities[index] > probabilities[bestIndex]) {
        bestIndex = index;
      }
    }

    return CategoryPrediction(
      category: _labels[bestIndex],
      confidence: probabilities[bestIndex],
    );
  }

  Future<void> _load() async {
    final raw = await rootBundle.loadString(_assetPath);
    final map = jsonDecode(raw) as Map<String, dynamic>;
    _labels = (map['labels'] as List<dynamic>).map((item) => item.toString()).toList();
    _vectorizers = (map['vectorizers'] as List<dynamic>)
        .map((item) => _VectorizerBlock.fromMap(item as Map<String, dynamic>))
        .toList();
    _intercept = (map['intercept'] as List<dynamic>).map((item) => (item as num).toDouble()).toList();
    _coef = (map['coef'] as List<dynamic>)
        .map(
          (row) => (row as List<dynamic>).map((value) => (value as num).toDouble()).toList(),
        )
        .toList();
  }

  @visibleForTesting
  Map<int, double> buildFeaturesForTest(String text) => _buildFeatures(text);

  Map<int, double> _buildFeatures(String text) {
    final features = <int, double>{};
    for (final vectorizer in _vectorizers) {
      features.addAll(_buildBlockFeatures(vectorizer, text));
    }
    return features;
  }

  Map<int, double> _buildBlockFeatures(_VectorizerBlock vectorizer, String text) {
    final block = <int, double>{};
    final counts = vectorizer.termCounts(text);
    for (final entry in counts.entries) {
      final localIndex = vectorizer.vocabulary[entry.key];
      if (localIndex == null) {
        continue;
      }
      var tf = entry.value;
      if (vectorizer.sublinearTf) {
        tf = 1 + math.log(tf);
      }
      block[localIndex] = (block[localIndex] ?? 0) + tf * vectorizer.idf[localIndex];
    }

    if (block.isEmpty) {
      return const {};
    }

    var sumSquares = 0.0;
    for (final value in block.values) {
      sumSquares += value * value;
    }
    if (sumSquares == 0) {
      return const {};
    }

    final norm = math.sqrt(sumSquares);
    return block.map(
      (index, value) => MapEntry(vectorizer.featureOffset + index, value / norm),
    );
  }

  List<double> _softmax(List<double> scores) {
    final maxScore = scores.reduce(math.max);
    final exponentials = scores.map((score) => math.exp(score - maxScore)).toList();
    final sum = exponentials.fold<double>(0, (left, right) => left + right);
    return exponentials.map((value) => value / sum).toList();
  }
}

class _VectorizerBlock {
  _VectorizerBlock({
    required this.vocabulary,
    required this.idf,
    required this.ngramMin,
    required this.ngramMax,
    required this.analyzer,
    required this.sublinearTf,
    required this.featureOffset,
  });

  factory _VectorizerBlock.fromMap(Map<String, dynamic> map) {
    final vocabularyRaw = map['vocabulary'] as Map<String, dynamic>;
    final ngramRange = map['ngram_range'] as List<dynamic>;
    return _VectorizerBlock(
      vocabulary: vocabularyRaw.map((key, value) => MapEntry(key, (value as num).toInt())),
      idf: (map['idf'] as List<dynamic>).map((value) => (value as num).toDouble()).toList(),
      ngramMin: (ngramRange[0] as num).toInt(),
      ngramMax: (ngramRange[1] as num).toInt(),
      analyzer: map['analyzer'] as String,
      sublinearTf: map['sublinear_tf'] as bool,
      featureOffset: (map['feature_offset'] as num).toInt(),
    );
  }

  final Map<String, int> vocabulary;
  final List<double> idf;
  final int ngramMin;
  final int ngramMax;
  final String analyzer;
  final bool sublinearTf;
  final int featureOffset;

  Map<String, double> termCounts(String text) {
    final terms = analyzer == 'char_wb' ? _charWbTerms(text) : _wordTerms(text);
    final counts = <String, double>{};
    for (final term in terms) {
      counts[term] = (counts[term] ?? 0) + 1;
    }
    return counts;
  }

  List<String> _wordTerms(String text) {
    final normalized = text.toLowerCase();
    final tokens = RegExp(r'[\p{L}\p{N}_]+', unicode: true)
        .allMatches(normalized)
        .map((match) => match.group(0)!)
        .where((token) => token.length >= 2)
        .toList();
    if (tokens.isEmpty) {
      return const [];
    }

    final terms = <String>[];
    if (ngramMin <= 1 && ngramMax >= 1) {
      terms.addAll(tokens);
    }
    if (ngramMin <= 2 && ngramMax >= 2) {
      for (var index = 0; index < tokens.length - 1; index++) {
        terms.add('${tokens[index]} ${tokens[index + 1]}');
      }
    }
    return terms;
  }

  List<String> _charWbTerms(String text) {
    final normalized = text.toLowerCase();
    final words = normalized.split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
    final terms = <String>[];
    for (final word in words) {
      final padded = ' $word ';
      for (var size = ngramMin; size <= ngramMax; size++) {
        if (padded.length < size) {
          continue;
        }
        for (var index = 0; index <= padded.length - size; index++) {
          terms.add(padded.substring(index, index + size));
        }
      }
    }
    return terms;
  }
}
