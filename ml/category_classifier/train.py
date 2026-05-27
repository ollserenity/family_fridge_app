import json
import sys
from pathlib import Path

import joblib
import matplotlib.pyplot as plt
import pandas as pd
import seaborn as sns
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
)
from sklearn.model_selection import GridSearchCV, StratifiedKFold, cross_val_score, train_test_split
from sklearn.pipeline import FeatureUnion, Pipeline
from sklearn.svm import LinearSVC

from config import (
    APP_CATEGORIES,
    DATASET_TO_APP_CATEGORY,
    DATA_PATH,
    LABELS_PATH,
    METRICS_PATH,
    MODEL_PATH,
    OUTPUT_DIR,
    REPORT_PATH,
)

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")


def load_dataset() -> tuple[pd.Series, pd.Series]:
    df = pd.read_csv(DATA_PATH, encoding="utf-8")
    if df.shape[1] < 2:
        raise ValueError("Ожидаются две колонки: название и тип")

    names = df.iloc[:, 0].astype(str).str.strip()
    raw_types = df.iloc[:, 1].astype(str).str.strip().str.lower()

    unknown = sorted(set(raw_types) - set(DATASET_TO_APP_CATEGORY))
    if unknown:
        raise ValueError(f"Неизвестные категории в датасете: {unknown}")

    labels = raw_types.map(DATASET_TO_APP_CATEGORY)
    mask = names.ne("") & labels.notna()
    return names[mask], labels[mask]


def build_vectorizer() -> FeatureUnion: #term frequency inverse document frequency     T    F-IDF векторизация 
    return FeatureUnion(
        [
            (
                "word",
                TfidfVectorizer(
                    lowercase=True,
                    analyzer="word", #анализирует целые слова
                    ngram_range=(1, 2), #учитываем1-2 слова
                    min_df=1, #учитывает слова, которые встречаются хотя бы 1 раз
                    max_features=6000, #ограничивает количество признаков
                    sublinear_tf=True, #TF = 1 + log(частота) - сглаживание
                ),
            ),
            (
                "char",
                TfidfVectorizer(
                    analyzer="char_wb", #анализирует посимвольно
                    ngram_range=(2, 5), #учитываем2-5 символов
                    min_df=1, 
                    max_features=10000, 
                    sublinear_tf=True, 
                ),
            ),
        ]
    )


def build_pipeline(classifier) -> Pipeline:
    return Pipeline(
        [
            ("tfidf", build_vectorizer()), #TF-IDF векторизация текст в чила
            ("clf", classifier), #классификатор числа в категории
        ]
    )


def evaluate_model(name: str, pipeline: Pipeline, x_train, x_test, y_train, y_test): #оценка модели
    pipeline.fit(x_train, y_train)
    y_pred = pipeline.predict(x_test)

    metrics = {
        "model": name,
        "accuracy": float(accuracy_score(y_test, y_pred)),
        "precision_macro": float(precision_score(y_test, y_pred, average="macro", zero_division=0)),
        "recall_macro": float(recall_score(y_test, y_pred, average="macro", zero_division=0)),
        "f1_macro": float(f1_score(y_test, y_pred, average="macro", zero_division=0)), #F1-score среднее по классам
        "f1_weighted": float(f1_score(y_test, y_pred, average="weighted", zero_division=0)), #F1-score для взвешенного среднего (с учетом весом)
    }

    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42) #кросс-валидация 5-fold
    cv_scores = cross_val_score(pipeline, x_train, y_train, cv=cv, scoring="f1_macro")
    metrics["cv_f1_macro_mean"] = float(cv_scores.mean())
    metrics["cv_f1_macro_std"] = float(cv_scores.std())

    report = classification_report(y_test, y_pred, zero_division=0)
    cm = confusion_matrix(y_test, y_pred, labels=APP_CATEGORIES)
    return metrics, report, cm, pipeline, y_pred


def tune_logistic_regression(x_train, y_train) -> tuple[Pipeline, dict]: #подбор гиперпараметров для лог регрессии
    pipeline = build_pipeline(
        LogisticRegression(
            max_iter=4000,
            class_weight="balanced", #редкие категории не забиваются частыми
            random_state=42,
        )
    )
    grid = GridSearchCV( #перебор гиперпараметров
        pipeline,
        param_grid={"clf__C": [0.5, 1, 2, 5, 10, 20]},
        cv=StratifiedKFold(n_splits=5, shuffle=True, random_state=42),
        scoring="f1_macro",
        n_jobs=1,
    )
    grid.fit(x_train, y_train)
    tuning = {
        "best_params": grid.best_params_,
        "best_cv_f1_macro": float(grid.best_score_),
    }
    return grid.best_estimator_, tuning


def plot_model_comparison(results: list[dict], output_path: Path) -> None:
    names = [item["model"] for item in results]
    accuracy = [item["accuracy"] for item in results]
    f1_macro = [item["f1_macro"] for item in results]
    cv_f1 = [item["cv_f1_macro_mean"] for item in results]

    x = range(len(names))
    width = 0.25
    fig, ax = plt.subplots(figsize=(10, 5))
    ax.bar([i - width for i in x], accuracy, width=width, label="Accuracy (test)")
    ax.bar(x, f1_macro, width=width, label="F1 macro (test)")
    ax.bar([i + width for i in x], cv_f1, width=width, label="F1 macro (CV train)")
    ax.set_xticks(list(x))
    ax.set_xticklabels(names)
    ax.set_ylim(0, 1.05)
    ax.set_ylabel("Score")
    ax.set_title("Сравнение моделей")
    ax.legend()
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


def plot_confusion_matrix(cm, output_path: Path) -> None:
    fig, ax = plt.subplots(figsize=(12, 10))
    sns.heatmap(
        cm,
        annot=True,
        fmt="d",
        cmap="Blues",
        xticklabels=APP_CATEGORIES,
        yticklabels=APP_CATEGORIES,
        ax=ax,
    )
    ax.set_xlabel("Предсказание")
    ax.set_ylabel("Факт")
    ax.set_title("Матрица ошибок (тестовая выборка)")
    plt.setp(ax.get_xticklabels(), rotation=45, ha="right")
    plt.setp(ax.get_yticklabels(), rotation=0)
    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


def plot_f1_by_class(y_test, y_pred, output_path: Path) -> None:
    report_dict = classification_report(
        y_test,
        y_pred,
        labels=APP_CATEGORIES,
        output_dict=True,
        zero_division=0,
    )
    f1_values = [report_dict[label]["f1-score"] for label in APP_CATEGORIES]

    fig, ax = plt.subplots(figsize=(12, 6))
    bars = ax.bar(APP_CATEGORIES, f1_values, color="#4C78A8")
    ax.set_ylim(0, 1.05)
    ax.set_ylabel("F1-score")
    ax.set_title("F1 по категориям (тестовая выборка)")
    ax.grid(axis="y", alpha=0.3)
    for bar, value in zip(bars, f1_values):
        ax.text(
            bar.get_x() + bar.get_width() / 2,
            bar.get_height() + 0.02,
            f"{value:.2f}",
            ha="center",
            va="bottom",
            fontsize=9,
        )
    plt.setp(ax.get_xticklabels(), rotation=45, ha="right")
    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


def plot_train_test_split_sizes(train_size: int, test_size: int, output_path: Path) -> None:
    fig, ax = plt.subplots(figsize=(6, 4))
    ax.pie(
        [train_size, test_size],
        labels=[f"Train ({train_size})", f"Test ({test_size})"],
        autopct="%1.1f%%",
        startangle=90,
        colors=["#72B7B2", "#F58518"],
    )
    ax.set_title("Разбиение датасета 80/20")
    fig.tight_layout()
    fig.savefig(output_path, dpi=150)
    plt.close(fig)


def save_sample_predictions(pipeline: Pipeline, x_test, y_test, output_path: Path) -> None:
    rows = []
    y_pred = pipeline.predict(x_test)
    proba = None
    if hasattr(pipeline.named_steps["clf"], "predict_proba"):
        proba = pipeline.predict_proba(x_test)

    for index, (text, actual, predicted) in enumerate(zip(x_test, y_test, y_pred)):
        row = {
            "name": text,
            "actual": actual,
            "predicted": predicted,
            "correct": actual == predicted,
        }
        if proba is not None:
            row["confidence"] = float(proba[index].max())
        rows.append(row)

    errors = [row for row in rows if not row["correct"]]
    payload = {"total": len(rows), "errors_count": len(errors), "errors": errors[:30]}
    output_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    plt.rcParams["font.family"] = "DejaVu Sans"

    x, y = load_dataset()
    print(f"Загружено записей: {len(x)}")
    print(f"Категорий: {y.nunique()}")

    x_train, x_test, y_train, y_test = train_test_split(
        x,
        y,
        test_size=0.2,
        random_state=42,
        stratify=y,
    )

    plot_train_test_split_sizes(len(x_train), len(x_test), OUTPUT_DIR / "train_test_split.png")

    tuned_pipeline, tuning_info = tune_logistic_regression(x_train, y_train)
    print(
        f"\nПодбор гиперпараметров LogisticRegression: {tuning_info['best_params']}, "
        f"CV F1 macro = {tuning_info['best_cv_f1_macro']:.4f}"
    )

    candidates = [
        ("LogisticRegression (tuned)", tuned_pipeline),
        (
            "LinearSVC",
            build_pipeline(LinearSVC(class_weight="balanced", random_state=42)),
        ),
    ]

    comparison: list[dict] = []
    best_name = ""
    best_pipeline: Pipeline | None = None
    best_metrics: dict | None = None
    best_report = ""
    best_cm = None
    best_pred = None

    for model_name, pipeline in candidates:
        if model_name != "LogisticRegression (tuned)":
            pipeline.fit(x_train, y_train)

        y_pred = pipeline.predict(x_test)
        metrics = {
            "model": model_name,
            "accuracy": float(accuracy_score(y_test, y_pred)),
            "precision_macro": float(
                precision_score(y_test, y_pred, average="macro", zero_division=0)
            ),
            "recall_macro": float(recall_score(y_test, y_pred, average="macro", zero_division=0)),
            "f1_macro": float(f1_score(y_test, y_pred, average="macro", zero_division=0)),
            "f1_weighted": float(f1_score(y_test, y_pred, average="weighted", zero_division=0)),
        }

        if model_name == "LogisticRegression (tuned)":
            metrics["cv_f1_macro_mean"] = tuning_info["best_cv_f1_macro"]
            metrics["cv_f1_macro_std"] = 0.0
            metrics["best_params"] = tuning_info["best_params"]
        else:
            cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
            cv_scores = cross_val_score(pipeline, x_train, y_train, cv=cv, scoring="f1_macro")
            metrics["cv_f1_macro_mean"] = float(cv_scores.mean())
            metrics["cv_f1_macro_std"] = float(cv_scores.std())

        report = classification_report(y_test, y_pred, zero_division=0)
        cm = confusion_matrix(y_test, y_pred, labels=APP_CATEGORIES)

        comparison.append(metrics)
        print(f"\n=== {model_name} ===")
        print(f"Accuracy: {metrics['accuracy']:.4f}")
        print(f"F1 macro: {metrics['f1_macro']:.4f}")
        print(f"CV F1 macro: {metrics['cv_f1_macro_mean']:.4f}")

        if best_metrics is None or metrics["f1_macro"] > best_metrics["f1_macro"]:
            best_name = model_name
            best_pipeline = pipeline
            best_metrics = metrics
            best_report = report
            best_cm = cm
            best_pred = y_pred

    assert best_pipeline is not None and best_metrics is not None and best_cm is not None and best_pred is not None

    plot_model_comparison(comparison, OUTPUT_DIR / "model_comparison.png")
    plot_confusion_matrix(best_cm, OUTPUT_DIR / "confusion_matrix.png")
    plot_f1_by_class(y_test, best_pred, OUTPUT_DIR / "f1_by_class.png")

    joblib.dump(best_pipeline, MODEL_PATH)

    metrics_payload = {
        "best_model": best_name,
        "train_size": len(x_train),
        "test_size": len(x_test),
        "tuning": tuning_info,
        "comparison": comparison,
        "best": best_metrics,
    }
    METRICS_PATH.write_text(json.dumps(metrics_payload, ensure_ascii=False, indent=2), encoding="utf-8")
    REPORT_PATH.write_text(best_report, encoding="utf-8")
    LABELS_PATH.write_text(
        json.dumps({"labels": APP_CATEGORIES}, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    save_sample_predictions(
        best_pipeline,
        x_test.tolist(),
        y_test.tolist(),
        OUTPUT_DIR / "test_errors.json",
    )

    print(f"\nЛучшая модель: {best_name}")
    print(f"Модель сохранена: {MODEL_PATH}")
    print(f"Графики: {OUTPUT_DIR}")
    print("\nОтчёт классификации:\n")
    print(best_report)


if __name__ == "__main__":
    main()
