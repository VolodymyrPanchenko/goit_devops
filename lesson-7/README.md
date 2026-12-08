# Домашнє завдання 7: Helm, Kubernetes та AWS

Автор: Панченко Володимир Леонідович.

Проєкт розгортає Django-застосунок із теми 4 в Amazon EKS через власний Helm chart. Terraform керує VPC, ECR, EKS та віддаленим backend. Helm створює Deployment, ConfigMap, Service типу LoadBalancer і HPA.

## Архітектура

```text
Браузер -> AWS LoadBalancer:80 -> Service django-app -> Django:8000
                                                     |
                                                     v
                                              PostgreSQL:5432

ECR -> Docker-образ Django 1.1 -> Deployment
ConfigMap + існуючий Secret postgres -> змінні середовища Django
Metrics Server -> CPU-метрики -> HPA -> від 2 до 6 подів Django
```

Регіон AWS: `us-west-2`. Кластер: `lesson-7-eks`. ECR: `lesson-5-ecr`. У кластері використовуються дві робочі ноди `t3.medium` у приватних підмережах VPC попереднього завдання. Node group допускає 2–3 ноди; HPA окремо масштабує кількість подів застосунку.

## Структура

```text
lesson-7/
  main.tf
  backend.tf
  outputs.tf
  .terraform.lock.hcl
  .gitignore
  README.md
  modules/
    s3-backend/
    vpc/
    ecr/
    eks/
  django/
    Dockerfile
    requirements.txt
    manage.py
    playground/
  charts/django-app/
    Chart.yaml
    values.yaml
    README.md
    templates/
      deployment.yaml
      service.yaml
      configmap.yaml
      hpa.yaml
      tests/test-connection.yaml
      ...
```

## Передумови

Потрібні AWS CLI з налаштованими обліковими даними, Terraform, Docker із запущеним Docker Engine, kubectl та Helm. Наведені команди виконуються по одній у PowerShell із каталогу `lesson-7`. Після помилки наступні команди не запускайте до її усунення.

## 1. Terraform та доступ до EKS

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan
terraform apply
terraform output
aws eks update-kubeconfig --region us-west-2 --name lesson-7-eks
kubectl get nodes
```

`terraform apply` запускайте після перегляду плану. Конфігурація призначена для продовження попереднього завдання: backend використовує існуючий S3-бакет `goit-lesson-5-tfstate-vp`, ключ `lesson-5/terraform.tfstate` та таблицю блокування `terraform-locks`.

## 2. Docker та ECR

```powershell
$image = '120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:1.1'
docker build -t $image ./django
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin 120569629086.dkr.ecr.us-west-2.amazonaws.com
docker push $image
aws ecr describe-images --repository-name lesson-5-ecr --image-ids imageTag=1.1 --region us-west-2
```

Образ `1.1` містить читання `ALLOWED_HOSTS` зі змінної середовища. Django слухає порт `8000`. У вихідному коді `SECRET_KEY` читається зі змінної `DJANGO_SECRET_KEY`; за її відсутності використовується явно навчальне значення. Ця зміна підготовки до публікації не застосовувалась до вже запущеного образу `1.1`.

## 3. PostgreSQL

PostgreSQL встановлюється окремим Helm release у namespace `default`:

```powershell
helm upgrade --install postgres oci://registry-1.docker.io/cloudpirates/postgres --version 0.18.0 --set-string image.tag=14 --set auth.username=django --set auth.database=django --set persistence.enabled=false --set fullnameOverride=postgres --namespace default --wait --timeout 5m
kubectl get pods,svc -n default
```

Це навчальна конфігурація без постійного сховища: дані можуть бути втрачені після перестворення пода PostgreSQL. Якщо release вже встановлений і працює, повторне встановлення не потрібне.

Django використовує БД та користувача `django`, Service `postgres:5432`. Пароль береться з існуючого Kubernetes Secret `postgres`, ключ `postgres-password`. Значення пароля не додається до ConfigMap або репозиторію.

## 4. Metrics Server

```powershell
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl -n kube-system rollout status deployment/metrics-server --timeout=120s
kubectl top nodes
```

Metrics Server надає CPU-метрики для HPA. Джерело: [офіційна інструкція](https://kubernetes-sigs.github.io/metrics-server/#installation). URL `latest` завантажує актуальний реліз на момент повторного виконання.

## 5. Helm chart Django

```powershell
helm lint ./charts/django-app --strict
helm template django-app ./charts/django-app
helm upgrade --install django-app ./charts/django-app --namespace default --wait --timeout 5m
kubectl exec deployment/django-app -- python manage.py migrate --noinput
```

У `values.yaml` задано:

| Параметр | Значення |
| --- | --- |
| Образ | `120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:1.1` |
| Service | `LoadBalancer`, порт `80`, порт Django `8000` |
| HPA | CPU, ціль `70%`, мінімум `2`, максимум `6` подів |
| CPU requests / limits | `100m` / `500m` на контейнер |
| Memory requests / limits | `128Mi` / `256Mi` на контейнер |
| ConfigMap | `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `ALLOWED_HOSTS` |
| Secret | `POSTGRES_PASSWORD` через `secretKeyRef` |

Deployment підключає ConfigMap через `envFrom`. Контрольна сума ConfigMap в анотації pod template забезпечує оновлення подів після зміни конфігурації через Helm. Перевірки startup/readiness/liveness звертаються до `/admin/login/`.

`ALLOWED_HOSTS: "*"` використовується для навчального розгортання з автоматично створеним DNS-іменем LoadBalancer. У Django залишено навчальний `DEBUG=True`; для production потрібні окремі налаштування безпеки та сервер застосунку. Ingress/TLS як бонусне завдання не налаштовувалися.

## 6. Перевірка

```powershell
helm list
kubectl get pods,svc,hpa
kubectl get configmap django-app
kubectl top pods
helm test django-app --logs
```

Адресу LoadBalancer можна отримати командою:

```powershell
kubectl get svc django-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

Відкрийте `http://<hostname>/admin/login/`. Маршрут `/` у цьому Django-проєкті не визначено. Для входу за потреби створіть адміністратора:

```powershell
kubectl exec -it deployment/django-app -- python manage.py createsuperuser
```

### Фактично підтверджений результат

За результатами перевірки 7 грудня 2026 року:

- Образ `1.1` завантажено в ECR; digest: `sha256:14a63a4148fafc727c1502ac2e7287a3c4af08e453502be069f00033f5dd3407`.
- Metrics Server успішно запущено; `kubectl top nodes` показує CPU та пам'ять.
- Helm release `django-app`: `deployed`, revision `1`.
- Два поди Django та PostgreSQL: `1/1 Running`.
- Service `django-app` отримав зовнішнє DNS-ім'я; сторінка входу Django відкривається в браузері.
- HPA отримує CPU-метрики: до навантаження `6–7%` при цілі `70%`; під навантаженням зафіксовано пік `437%` і масштабування `2 → 4 → 6` реплік.
- `helm test django-app --logs`: `Phase: Succeeded`, повідомлення `remote file exists`.

### Навантажувальне тестування HPA

Динамічне масштабування підтверджено практично. HPA налаштовано на `2–6` реплік із цільовим використанням CPU `70%` від CPU requests. До навантаження використання CPU становило `6–7%`.

Для тестування використовувався тимчасовий под `load-generator` з BusyBox і чотирма паралельними циклами HTTP-запитів до Django. Запуск навантаження:

```powershell
kubectl run load-generator --image=busybox:1.36 --restart=Never -- /bin/sh -c 'for i in 1 2 3 4; do (while true; do wget -q -O /dev/null http://django-app/admin/login/; done) & done; wait'
```

Спостерігайте за HPA в іншому вікні PowerShell:

```powershell
kubectl get hpa django-app -w
```

Для додаткової перевірки поточної кількості подів і використання ресурсів:

```powershell
kubectl get pods
kubectl top pods
```

Фрагмент фактичних результатів `kubectl get hpa django-app -w`:

| CPU відносно requests / ціль | Репліки |
| --- | --- |
| `7%/70%` | `2` |
| `6%/70%` | `2` |
| `18%/70%` | `2` |
| `349%/70%` | `2` |
| `437%/70%` | `4` |
| `365%/70%` | `6` |
| `312%/70%` | `6` |

Пікове зафіксоване використання CPU відносно requests — `437%`. HPA успішно збільшив кількість реплік: `2 → 4 → 6`. Цей відсоток розраховано від CPU requests контейнерів, а не від усієї потужності нод.

Після тестування зупиніть спостереження за допомогою `Ctrl+C` та видаліть генератор навантаження:

```powershell
kubectl delete pod load-generator --ignore-not-found
```

### Діагностика `<unknown>/70%` та виправлення Helm-тесту

Під час перевірки HPA показував `<unknown>/70%`. Причиною був тестовий под Helm: він мав мітки застосунку, але не мав CPU requests. Після його видалення HPA запрацював; у шаблоні тесту змінено мітки та додано автоматичне видалення успішного тестового пода.
