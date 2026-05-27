import json
import sys
from pathlib import Path

import joblib
import numpy as np
from sklearn.metrics import accuracy_score

from config import APP_CATEGORIES, DATA_PATH, MODEL_PATH, OUTPUT_DIR, ROOT

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

ASSET_PATH = ROOT.parent.parent / "assets" / "ml" / "product_category_model.json"


def export_vectorizer(name: str, vectorizer) -> dict:
    vocabulary = {term: int(index) for term, index in vectorizer.vocabulary_.items()}
    return {
        "name": name,
        "vocabulary": vocabulary,
        "idf": vectorizer.idf_.astype(float).tolist(),
        "ngram_range": list(vectorizer.ngram_range),
        "analyzer": vectorizer.analyzer,
        "sublinear_tf": bool(vectorizer.sublinear_tf),
        "norm": vectorizer.norm,
        "use_idf": bool(vectorizer.use_idf),
        "feature_offset": 0,
    }


def main() -> None:
    pipeline = joblib.load(MODEL_PATH)
    feature_union = pipeline.named_steps["tfidf"]
    word_vectorizer = feature_union.named_transformers["word"]
    char_vectorizer = feature_union.named_transformers["char"]
    classifier = pipeline.named_steps["clf"]

    word_block = export_vectorizer("word", word_vectorizer)
    char_block = export_vectorizer("char", char_vectorizer)
    char_block["feature_offset"] = len(word_vectorizer.vocabulary_)

    payload = {
        "version": 1,
        "labels": classifier.classes_.tolist(),
        "vectorizers": [word_block, char_block],
        "intercept": classifier.intercept_.astype(float).tolist(),
        "coef": classifier.coef_.astype(float).tolist(),
    }

    ASSET_PATH.parent.mkdir(parents=True, exist_ok=True)
    ASSET_PATH.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    print(f"Экспортировано: {ASSET_PATH}")
    print(f"Размер: {ASSET_PATH.stat().st_size / 1024:.1f} KB")
    print(f"Признаков: {len(word_vectorizer.vocabulary_) + len(char_vectorizer.vocabulary_)}")
    print(f"Классов: {len(classifier.classes_)}")

    import pandas as pd
    from config import DATASET_TO_APP_CATEGORY

    df = pd.read_csv(DATA_PATH, encoding="utf-8")
    names = df.iloc[:, 0].astype(str).str.strip().tolist()
    labels = (
        df.iloc[:, 1].astype(str).str.strip().str.lower().map(DATASET_TO_APP_CATEGORY).tolist()
    )
    predictions = pipeline.predict(names)
    accuracy = accuracy_score(labels, predictions)
    print(f"Проверка на всём датасете: accuracy = {accuracy:.4f}")

    golden = {}
    for sample in ["Молоко 3.2%", "Батон нарезной", "Помидоры черри", "Лосось слабосоленый"]:
        proba = classifier.predict_proba(pipeline.named_steps["tfidf"].transform([sample]))[0]
        golden[sample] = {
            "label": pipeline.predict([sample])[0],
            "confidence": float(proba.max()),
        }

    golden_path = OUTPUT_DIR / "flutter_golden.json"
    golden_path.write_text(json.dumps(golden, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Эталонные примеры: {golden_path}")


if __name__ == "__main__":
    main()
