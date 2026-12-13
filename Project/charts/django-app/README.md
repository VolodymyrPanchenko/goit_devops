# Helm-чарт Django

Цей чарт розгортає Django-застосунок із заняття 4 з образу в ECR, надає доступ до порту 8000 через LoadBalancer на порту 80 та масштабує застосунок від 2 до 6 реплік за цільового використання CPU 70%. Запит CPU становить 100m на под. Для роботи HPA у кластері має бути Metrics Server.

Розділ `config` у `values.yaml` перетворюється на ConfigMap і підключається через `envFrom`. Пароль PostgreSQL читається з наявного Secret `postgres`, ключ `postgres-password`, у просторі імен релізу. PostgreSQL має вже працювати в цьому просторі імен із базою даних і користувачем `django`.

`ALLOWED_HOSTS: "*"` використовується для автоматично створеного імені LoadBalancer у цьому домашньому завданні. Для постійного домену вкажіть конкретне ім'я. Налаштування Django мають читати `ALLOWED_HOSTS` зі змінної середовища, тому перед розгортанням чарта потрібно перебудувати образ. Версія 1.1 містить цю зміну; раніше завантажений образ 1.0 її не містить.

Для ручного розгортання виконуйте ці команди в PowerShell із каталогу `Project` основного репозиторію:

```powershell
$image = '120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:1.1'

docker build -t $image ./django
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin 120569629086.dkr.ecr.us-west-2.amazonaws.com

docker push $image

helm lint ./charts/django-app --strict
helm template django-app ./charts/django-app
helm upgrade --install django-app ./charts/django-app --namespace default --wait --timeout 5m
kubectl exec deployment/django-app -- python manage.py migrate --noinput
kubectl get pods,svc,hpa
kubectl top pods
helm test django-app --logs
```

Перевіряйте успішне завершення кожної команди перед запуском наступної. Для команд Helm потрібен `helm.exe` у PATH; локально він установлений у `C:\ProgramData\chocolatey\bin\helm.exe`.

Відкрийте `http://<LoadBalancer hostname>/admin/login/`. Маршрут `/` у застосунку не визначено. Для створення адміністратора виконайте `kubectl exec -it deployment/django-app -- python manage.py createsuperuser`.

Чарт не встановлює PostgreSQL або Metrics Server. Якщо HPA показує CPU як `<unknown>`, перед перевіркою масштабування виконайте `kubectl get apiservice v1beta1.metrics.k8s.io` та `kubectl top pods`.
