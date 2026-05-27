Файл	                    Назначение
lib/services/product_category_classifier.dart           TF-IDF + логистическая регрессия на Dart
lib/constants/product_categories.dart           общий список категорий
assets/ml/product_category_model.json           веса модели
ml/category_classifier/export_for_flutter.py        экспорт после переобучения
test/product_category_classifier_test.dart          тесты совпадения с Python


Цепочка в проекте
Этап	Где	Что
Обучение        ml/category_classifier/train.py     sklearn: TF-IDF (word + char) + классификатор → joblib.dump
Оригинал        ml/category_classifier/output/product_category_model.joblib ~1 МБ, scikit-learn pipeline
Экспорт     ml/category_classifier/export_for_flutter.py        joblib.load → JSON
В приложении        assets/ml/product_category_model.json   веса для Dart
Инференс    lib/services/product_category_classifier.dart   TF-IDF + логрегрессия на устройстве


экспорт:
dataset.csv → train.py → product_category_model.joblib
                              ↓
                    export_for_flutter.py
                              ↓
              assets/ml/product_category_model.json
                              ↓
              product_category_classifier.dart (на телефоне)

