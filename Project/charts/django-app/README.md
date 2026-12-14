# Helm-чарт Django

Локальна вихідна копія чарта з попереднього завдання. У CI/CD заняття 8–9 Argo CD використовує чарт із [GitOps-репозиторію](https://github.com/VolodymyrPanchenko/goit-devops-gitops/tree/main/charts/django-app), гілка `main`. Jenkins збирає образ, публікує його в ECR та оновлює `image.tag` у `values.yaml` цього репозиторію. Argo CD автоматично застосовує зміни в EKS.

Інструкції запуску та перевірки конвеєра наведено в [основному README](../../README.md).

## Ресурси та залежності

- Deployment Django з образом із ECR, ConfigMap і перевірками `/admin/login/`.
- Service типу `LoadBalancer`: зовнішній порт `80`, порт контейнера `8000`.
- HPA: від `2` до `6` реплік, ціль CPU `70%`; потрібен наявний Metrics Server.
- Наявний PostgreSQL із базою та користувачем `django`. Пароль надходить із Secret `postgres`, ключ `postgres-password`, у просторі імен застосунку.

Розділ `config` у `values.yaml` формує ConfigMap і підключається через `envFrom`. `ALLOWED_HOSTS: "*"` дозволяє звернення через згенероване DNS-ім'я LoadBalancer у навчальному середовищі. PostgreSQL і Metrics Server цим чартом не встановлюються.

## Локальна перевірка чарта

З каталогу `Project`:

```powershell
helm lint ./charts/django-app --strict
helm template django-app ./charts/django-app
```

Зміни робочого застосунку надходять через GitOps-репозиторій. Після передачі застосунку під керування Argo CD окреме ручне оновлення Helm-релізу не потрібне.
