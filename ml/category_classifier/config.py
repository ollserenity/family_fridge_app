from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATA_PATH = ROOT / "data" / "dataset.csv"
OUTPUT_DIR = ROOT / "output"
MODEL_PATH = OUTPUT_DIR / "product_category_model.joblib"
METRICS_PATH = OUTPUT_DIR / "metrics.json"
REPORT_PATH = OUTPUT_DIR / "classification_report.txt"
LABELS_PATH = OUTPUT_DIR / "labels.json"

APP_CATEGORIES = [
    "Молочные",
    "Выпечка",
    "Овощи",
    "Фрукты",
    "Мясо",
    "Рыба",
    "Морепродукты",
    "Соусы",
    "Напитки",
    "Заморозка",
    "Десерты",
    "Крупы",
    "Сладкое",
    "Другое",
]

DATASET_TO_APP_CATEGORY = {
    "молочные": "Молочные",
    "выпечка": "Выпечка",
    "овощи": "Овощи",
    "фрукты": "Фрукты",
    "мясо": "Мясо",
    "рыба": "Рыба",
    "морепродукты": "Морепродукты",
    "соусы": "Соусы",
    "напитки": "Напитки",
    "заморозка": "Заморозка",
    "десерты": "Десерты",
    "крупы": "Крупы",
    "сладкое": "Сладкое",
    "другое": "Другое",
}
