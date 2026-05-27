import sys

import joblib

from config import MODEL_PATH

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def predict_category(product_name: str) -> tuple[str, float | None]:
    pipeline = joblib.load(MODEL_PATH)
    name = product_name.strip()
    if not name:
        raise ValueError("Название продукта не может быть пустым")

    category = pipeline.predict([name])[0]
    confidence = None
    classifier = pipeline.named_steps["clf"]
    if hasattr(classifier, "predict_proba"):
        proba = classifier.predict_proba(pipeline.named_steps["tfidf"].transform([name]))
        confidence = float(proba.max())

    return category, confidence


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Использование: python predict.py \"Молоко 2.5%\"")
        raise SystemExit(1)

    label, score = predict_category(" ".join(sys.argv[1:]))
    if score is None:
        print(label)
    else:
        print(f"{label} (уверенность: {score:.2%})")
