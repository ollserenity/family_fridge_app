import json
import sys
from pathlib import Path

import joblib

from config import MODEL_PATH, OUTPUT_DIR

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

SAMPLES = [
    "Молоко 3.2%",
    "Батон нарезной",
    "Помидоры черри",
    "Лосось слабосоленый",
]


def main() -> None:
    pipeline = joblib.load(MODEL_PATH)
    vectorizer = pipeline.named_steps["tfidf"]
    result = {}
    for sample in SAMPLES:
        matrix = vectorizer.transform([sample]).tocoo()
        result[sample] = {
            "label": pipeline.predict([sample])[0],
            "features": [
                {"index": int(col), "value": float(value)}
                for col, value in zip(matrix.col, matrix.data)
            ],
        }

    path = OUTPUT_DIR / "flutter_feature_vectors.json"
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    print(path)


if __name__ == "__main__":
    main()
