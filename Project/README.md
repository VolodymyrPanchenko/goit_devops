# Домашнє завдання 8–9: Jenkins, Argo CD та GitOps

Автор: Панченко Володимир Леонідович.

Проєкт розгортає Django-застосунок із теми 4 в Amazon EKS через власний Helm-чарт. Terraform керує VPC, ECR, EKS та віддаленим backend. Helm створює Deployment, ConfigMap, Service типу LoadBalancer і HPA.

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

Регіон AWS: `us-west-2`. Кластер: `lesson-7-eks`. ECR: `lesson-5-ecr`. У кластері використовуються дві робочі ноди `t3.medium` у приватних підмережах VPC попереднього завдання. Група робочих вузлів допускає 2–3 ноди; HPA окремо масштабує кількість подів застосунку.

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

PostgreSQL встановлюється окремим Helm-реліз у просторі імен `default`:

```powershell
helm upgrade --install postgres oci://registry-1.docker.io/cloudpirates/postgres --version 0.18.0 --set-string image.tag=14 --set auth.username=django --set auth.database=django --set persistence.enabled=false --set fullnameOverride=postgres --namespace default --wait --timeout 5m
kubectl get pods,svc -n default
```

Це навчальна конфігурація без постійного сховища: дані можуть бути втрачені після перестворення пода PostgreSQL. Якщо реліз вже встановлений і працює, повторне встановлення не потрібне.

Django використовує БД та користувача `django`, Service `postgres:5432`. Пароль береться з існуючого Kubernetes Secret `postgres`, ключ `postgres-password`. Значення пароля не додається до ConfigMap або репозиторію.

## 4. Metrics Server

```powershell
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl -n kube-system rollout status deployment/metrics-server --timeout=120s
kubectl top nodes
```

Metrics Server надає CPU-метрики для HPA. Джерело: [офіційна інструкція](https://kubernetes-sigs.github.io/metrics-server/#installation). URL `latest` завантажує актуальний реліз на момент повторного виконання.

## 5. Helm-чарт Django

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
| Запити / обмеження CPU | `100m` / `500m` на контейнер |
| Запити / обмеження пам'яті | `128Mi` / `256Mi` на контейнер |
| ConfigMap | `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `ALLOWED_HOSTS` |
| Secret | `POSTGRES_PASSWORD` через `secretKeyRef` |

Deployment підключає ConfigMap через `envFrom`. Контрольна сума ConfigMap в анотації шаблону пода забезпечує оновлення подів після зміни конфігурації через Helm. Перевірки startup/readiness/liveness звертаються до `/admin/login/`.

`ALLOWED_HOSTS: "*"` використовується для навчального розгортання з автоматично створеним DNS-іменем LoadBalancer. У Django залишено навчальний `DEBUG=True`; для промислового середовища потрібні окремі налаштування безпеки та сервер застосунку. Ingress/TLS як бонусне завдання не налаштовувалися.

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
- Helm-реліз `django-app`: `deployed`, revision `1`.
- Два поди Django та PostgreSQL: `1/1 Running`.
- Service `django-app` отримав зовнішнє DNS-ім'я; сторінка входу Django відкривається в браузері.
- HPA отримує CPU-метрики: до навантаження `6–7%` при цілі `70%`; під навантаженням зафіксовано пік `437%` і масштабування `2 → 4 → 6` реплік.
- `helm test django-app --logs`: `Phase: Succeeded`, повідомлення `remote file exists`.

### Навантажувальне тестування HPA

Динамічне масштабування підтверджено практично. HPA налаштовано на `2–6` реплік із цільовим використанням CPU `70%` від запитів CPU. До навантаження використання CPU становило `6–7%`.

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

| CPU відносно запитів CPU / ціль | Репліки |
| --- | --- |
| `7%/70%` | `2` |
| `6%/70%` | `2` |
| `18%/70%` | `2` |
| `349%/70%` | `2` |
| `437%/70%` | `4` |
| `365%/70%` | `6` |
| `312%/70%` | `6` |

Пікове зафіксоване використання CPU відносно запитів CPU — `437%`. HPA успішно збільшив кількість реплік: `2 → 4 → 6`. Цей відсоток розраховано від запитів CPU контейнерів, а не від усієї потужності нод.

Після тестування зупиніть спостереження за допомогою `Ctrl+C` та видаліть генератор навантаження:

```powershell
kubectl delete pod load-generator --ignore-not-found
```

### Діагностика `<unknown>/70%` та виправлення Helm-тесту

Під час перевірки HPA показував `<unknown>/70%`. Причиною був тестовий под Helm: він мав мітки застосунку, але не мав запитів CPU. Після його видалення HPA запрацював; у шаблоні тесту змінено мітки та додано автоматичне видалення успішного тестового пода.

## Заняття 8–9: підготовка Jenkins

Додано код модуля `modules/jenkins`: `jenkins.tf`, `variables.tf`, `providers.tf`, `values.yaml`, `outputs.tf`. Провайдери передаються з кореневого `main.tf`; `values.yaml` обробляється через Terraform `templatefile`.

- Jenkins chart `5.15.9` встановлюється у просторі імен `jenkins`, Service — `ClusterIP`.
- Налаштування, завдання та історія Jenkins зберігаються на PVC `8Gi` зі StorageClass `jenkins-gp3`.
- `modules/eks/aws_ebs_csi_driver.tf` додає постачальника OIDC, окрему IAM-роль драйвера та доповнення EBS CSI `v1.69.0-eksbuild.1`, перевірений для поточного EKS `1.37`.
- Агент Kubernetes має мітку `kaniko-git`, стандартний контейнер `jnlp` та контейнери `kaniko` і `git` зі спільним робочим каталогом `/home/jenkins/agent`. Одночасно запускається не більше одного агента.
- Збірка виконується через `/kaniko/executor`, Git-команди — у контейнері `git`. Демон Docker і привілейований режим не потрібні.
- ServiceAccount `jenkins-agent` отримує тимчасові AWS-права через IRSA. Публікацію дозволено лише до існуючого ECR `lesson-5-ecr`; права робочих нод не розширюються.
- Пароль адміністратора генерує Helm-чарт. Ключі доступу AWS і пароль адміністратора у файлах не зберігаються.

Після окремо погодженого розгортання команди доступу можна отримати так:

```powershell
terraform output -raw jenkins_port_forward_command
terraform output -raw jenkins_admin_password_command
```

Перша команда виводить команду `port-forward` для запуску в окремому терміналі. Після її запуску Jenkins доступний за `http://localhost:8080`. Друга виводить PowerShell-команду читання та декодування пароля з Kubernetes Secret; її потрібно виконати окремо. Ім'я адміністратора — `admin`.

Jenkins, його інфраструктурні залежності та Argo CD встановлено через Terraform. Налаштування конвеєра й результати наскрізної перевірки наведено нижче.

## Заняття 8–9: Jenkinsfile та GitOps-репозиторій

Другий репозиторій: https://github.com/VolodymyrPanchenko/goit-devops-gitops, гілка `main`, chart `charts/django-app`. До нього скопійовано наявний chart без зміни шаблонів та початкового тегу образу `1.1`. Надалі Jenkins змінює `image.tag` саме там. Локальний `Project/charts/django-app` залишається вихідною копією із заняття 7.

```text
Зміна Django в goit_devops/lesson-8-9
  -> Jenkins Agent (Git + Kaniko)
  -> ECR lesson-5-ecr:<commit SHA>-<build number>
  -> commit image.tag у goit-devops-gitops/main
  -> Argo CD -> існуючий EKS (після налаштування Argo CD)
```

Після окремо погодженої установки Jenkins:

1. У `Manage Jenkins -> Credentials -> System -> Global credentials` створити облікові дані типу **Username with password**: ID `github-gitops`, Username `VolodymyrPanchenko`, Password — створений токен GitHub із деталізованими правами. Токен повинен мати `Contents: Read and write` лише для `goit-devops-gitops`. Не додавати його до Git, налаштувань Terraform або Jenkinsfile.
2. Перед налаштуванням завдання зберегти та опублікувати зміни основного репозиторію в гілці `lesson-8-9`, щоб GitHub містив `Project/Jenkinsfile` і каталог `Project/django`.
3. Створити завдання **Pipeline** з **Pipeline script from SCM -> Git**, Repository URL `https://github.com/VolodymyrPanchenko/goit_devops.git`, Branch Specifier `*/lesson-8-9`, Script Path `Project/Jenkinsfile`. Для читання публічного основного репозиторію облікові дані не потрібні; `github-gitops` використовується всередині конвеєра лише для другого репозиторію.
4. Один раз натиснути **Build Now**. Конвеєр використовує агента з міткою `kaniko-git`; після першого запуску перевіряє зміни SCM кожні п'ять хвилин.

Етапи `Project/Jenkinsfile`:

- отримання поточного коміту вихідного репозиторію;
- формування тегу `<перші 12 символів SHA>-<BUILD_NUMBER>`;
- збірка за допомогою Kaniko з `Project/django/Dockerfile` та публікація в наявний ECR через IRSA;
- лише після успішної публікації образу — отримання гілки `main` другого репозиторію, оновлення тільки `image.tag`, створення коміту та звичайне відправлення змін без примусового перезапису.

Облікові дані GitHub передаються через `withCredentials` і тимчасовий `GIT_ASKPASS`: URL репозиторію не містить токена, файл askpass містить лише посилання на змінні середовища та видаляється після завершення етапу командної оболонки. Одночасні запуски завдання вимкнено. Якщо відправлення змін конфліктує зі сторонніми змінами, завдання завершується помилкою, не переписуючи історію `main`.

Jenkinsfile пройшов перевірку валідатором Declarative Pipeline та реальний запуск. Jenkins і Argo CD встановлено; підтверджені результати наведено в кінці README.

## Заняття 8–9: Argo CD

Модуль `modules/argo_cd` відповідає структурі навчального матеріалу:

```text
modules/argo_cd/
  argo_cd.tf
  variables.tf
  providers.tf
  values.yaml
  outputs.tf
  charts/
    Chart.yaml
    values.yaml
    templates/
      application.yaml
      repository.yaml
```

У `main.tf` підключено модуль `argo_cd`. Перший Helm-реліз установлює `argo-cd` версії чарта `5.46.4` у простір імен `argocd`. Другий реліз, `argo-cd-apps`, установлює локальний чарт Applications після першого через `depends_on`.

Як у навчальному матеріалі, інтерфейс Argo CD використовує Service типу `LoadBalancer` з HTTPS-портом `443`. Підтримуваний параметр цієї версії чарта — `server.service.servicePortHttps`. Фактичне ім'я сервісу за стандартними шаблонами — `argo-cd-argocd-server`.

Application `django-app` має такі параметри:

| Параметр | Значення |
| --- | --- |
| Репозиторій | `https://github.com/VolodymyrPanchenko/goit-devops-gitops.git` |
| Гілка | `main` |
| Шлях до чарта | `charts/django-app` |
| Файл значень | `values.yaml` |
| Ім'я Helm-релізу застосунку | `django-app` |
| Цільовий кластер | `https://kubernetes.default.svc` |
| Простір імен застосунку | `default` |
| Автоматична синхронізація | увімкнена |
| `prune` / `selfHeal` | `true` / `true` |

Ім'я Application, ім'я релізу та простір імен узгоджені з наявним Django, щоб використовувати ті самі об'єкти Kubernetes. PostgreSQL, його Secret та Metrics Server залишаються наявними залежностями поза цим Application. Значення `image.tag` береться з GitOps-репозиторію без перевизначення в Argo CD.

Шаблон `repository.yaml` створює конфігураційний Secret для публічного Git-репозиторію без логіна або токена. Перевірка TLS увімкнена (`insecure: 'false'`); Git LFS не використовується. Токен із правом запису потрібен Jenkins, а не Argo CD.

Локальні перевірки з каталогу `Project`:

```powershell
terraform fmt -check -recursive
terraform validate
helm lint ./modules/argo_cd/charts --strict --values ./modules/argo_cd/values.yaml
helm template argo-cd-apps ./modules/argo_cd/charts --namespace argocd --values ./modules/argo_cd/values.yaml
```

Після окремо погодженого застосування Terraform:

```powershell
terraform output -raw argo_cd_load_balancer_hostname_command
terraform output -raw argo_cd_admin_password_command
```

Ці outputs виводять команди; виконайте їх окремо в PowerShell з контекстом `lesson-7-eks`. Перша команда поверне зовнішнє DNS-ім'я балансувальника. Відкрийте `https://<DNS-ім'я>` та ввійдіть як `admin`, використовуючи початковий пароль з другої команди. Пароль не записується у файли проєкту.

Перевірка після розгортання:

```powershell
kubectl get pods,svc -n argocd
kubectl get applications.argoproj.io django-app -n argocd
kubectl get applications.argoproj.io django-app -n argocd -o jsonpath='{.status.sync.status}'
kubectl get applications.argoproj.io django-app -n argocd -o jsonpath='{.status.health.status}'
kubectl get deployment django-app -n default -o jsonpath='{.spec.template.spec.containers[0].image}'
```

Очікувані стани — `Synced` та `Healthy`. Успішне завершення Helm-релізів саме по собі не підтверджує ці стани Application. Після передачі Django під керування Argo CD не виконуйте для нього окремі `helm upgrade` або `helm uninstall`: подальші зміни надходять через Git.

Terraform-конфігурацію застосовано. Наскрізну перевірку Jenkins → ECR → Git → Argo CD → EKS виконано 13 грудня 2026 року; докази наведено нижче.

## Підтверджена наскрізна перевірка — 13 грудня 2026 року

Jenkins успішно виконав усі три етапи завдання `django-ci`, а Argo CD автоматично застосував новий образ без ручного запуску синхронізації.

| Перевірка | Підтверджений результат |
| --- | --- |
| Jenkins | Збірка №4, `SUCCESS`, тривалість приблизно 72 секунди |
| Вихідний коміт | `e6d001858ee6f41d647457d094244da71ecae1be`, гілка `lesson-8-9` |
| Тег ECR | `e6d001858ee6-4` у `lesson-5-ecr` |
| Digest образу | `sha256:b9bb7c8944c7a3fd898dc48f6c9bbe1b0a482546b8f84780e23523235236fdf4` |
| GitOps | Коміт `8b9aa3ba4ec44302c1ec3efac5ebf106de82f069` від `Jenkins` у `main` |
| Повідомлення коміту | `Update Django image to e6d001858ee6-4` |
| Argo CD | `Synced`, `Healthy`, ревізія `8b9aa3ba4ec44302c1ec3efac5ebf106de82f069` |
| Deployment Django | Образ із тегом `e6d001858ee6-4`, дві оновлені та дві готові репліки |
| HTTP-перевірка | `/admin/login/` на наявному LoadBalancer Django повернув `200` після оновлення |

[Коміт Jenkins у GitOps-репозиторії](https://github.com/VolodymyrPanchenko/goit-devops-gitops/commit/8b9aa3ba4ec44302c1ec3efac5ebf106de82f069). [Лог збірки №4](http://localhost:8081/job/django-ci/4/console) доступний під час роботи локального тунелю до Jenkins.

Фрагмент фактичного лога збірки №4:

```text
[Pipeline] { (Checkout source)
[Pipeline] { (Build and push to ECR)
INFO[0013] Pushing image to 120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:e6d001858ee6-4
INFO[0014] Pushed 120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr@sha256:b9bb7c8944c7a3fd898dc48f6c9bbe1b0a482546b8f84780e23523235236fdf4
[Pipeline] { (Update GitOps main)
[main 8b9aa3b] Update Django image to e6d001858ee6-4
Finished: SUCCESS
```

Перевірка застосованого образу та стану:

```text
deployment "django-app" successfully rolled out
120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:e6d001858ee6-4
2 updated, 2 ready
Synced
Healthy
8b9aa3ba4ec44302c1ec3efac5ebf106de82f069
```

У конфігурації Jenkins увімкнено `controller.installLatestPlugins: true` та `controller.overwritePlugins: true`, щоб завантажувати узгоджені залежності й замінювати попередній набір плагінів на PVC. Після перезапуску підтверджено активність Declarative Pipeline. Необов'язкову опцію `timestamps()` прибрано; рядок зміни `image.tag` екрановано для виконання через Groovy.

Якщо порт `8080` зайнятий локальним Jenkins, для Jenkins в EKS використовуйте окремий порт:

```powershell
kubectl --context arn:aws:eks:us-west-2:120569629086:cluster/lesson-7-eks -n jenkins port-forward svc/jenkins 8081:8080
```

Тоді відкрийте `http://127.0.0.1:8081/`. Термінал із тунелем має залишатися відкритим.
