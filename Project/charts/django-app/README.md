# Helm-чарт Django

Jenkins оновлює `image.tag` у `Project/charts/django-app/values.yaml` гілки `final-project`.
Argo CD передає фактичну адресу ECR замість прикладу в `image.repository`, а також параметри RDS.
Пароль надходить із Secret `default/django-db`, ключ `password`.

Сервіс типу ClusterIP доступний через `kubectl -n default port-forward svc/django-app 8000:80`.
Відкрийте http://localhost:8000/admin/login/. [Інструкція](../../docs/infrastructure.md).
