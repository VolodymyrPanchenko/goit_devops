# Перевірка розгортання в Amazon EKS

## Amazon ECR

### Розгорнутий образ зі збірки №2

Тег `11641d03b37e-2` у відповіді ECR збігається зі значенням `image.tag` у [Helm-чарті Django](../charts/django-app/values.yaml). Jenkins записав його в [коміті 8a982a9](https://github.com/VolodymyrPanchenko/goit_devops/commit/8a982a90858bf275655f2ae07d8b370f50013f57), який синхронізував Argo CD.

```powershell
aws ecr describe-images --region us-west-2 --repository-name goit-final-ecr --image-ids imageTag=11641d03b37e-2 --query 'imageDetails[].{Tags:imageTags,Pushed:imagePushedAt,Digest:imageDigest}' --output table
```

```text
---------------------------------------------------------------------------------------
|                                   DescribeImages                                    |
+--------+----------------------------------------------------------------------------+
|  Digest|  sha256:122c8e9632c76570c5a606d0ab0c1694a364205a3b8ff9c2844a39048598dd83   |
|  Pushed|  2026-12-25T22:24:30.862000+02:00                                          |
+--------+----------------------------------------------------------------------------+
||                                       Tags                                        ||
|+-----------------------------------------------------------------------------------+|
||  11641d03b37e-2                                                                   ||
|+-----------------------------------------------------------------------------------+|
```

### Перша збірка та виправлення доступу

Фрагмент журналу Kaniko зі збірки №1. Ідентифікатор облікового запису AWS приховано. Образ потрапив у ECR, але наступний етап запису тегу до GitHub завершився помилкою 403.

```text
INFO[0015] Pushing image to <account-id>.dkr.ecr.us-west-2.amazonaws.com/goit-final-ecr:11641d03b37e-1
INFO[0016] Pushed <account-id>.dkr.ecr.us-west-2.amazonaws.com/goit-final-ecr@sha256:eebcbaa2f935c2c19cc679454705a5d44d989e0f10f7c6ca85858bbfe080979e
```

Після виправлення дозволів GitHub збірка №2 завершилася успішно. Argo CD розгорнув образ із тегом `11641d03b37e-2`. Наведений вище digest стосується лише першої збірки.

## RDS PostgreSQL

Вивід команди `kubectl exec deployment/django-app -- python manage.py migrate --noinput` після розгортання збірки №2.

```text
Operations to perform:
  Apply all migrations: admin, auth, contenttypes, sessions
Running migrations:
  Applying contenttypes.0001_initial... OK
  Applying auth.0001_initial... OK
  Applying admin.0001_initial... OK
  Applying admin.0002_logentry_remove_auto_add... OK
  Applying admin.0003_logentry_add_action_flag_choices... OK
  Applying contenttypes.0002_remove_content_type_name... OK
  Applying auth.0002_alter_permission_name_max_length... OK
  Applying auth.0003_alter_user_email_max_length... OK
  Applying auth.0004_alter_user_username_opts... OK
  Applying auth.0005_alter_user_last_login_null... OK
  Applying auth.0006_require_contenttypes_0002... OK
  Applying auth.0007_alter_validators_add_error_messages... OK
  Applying auth.0008_alter_user_username_max_length... OK
  Applying auth.0009_alter_user_last_name_max_length... OK
  Applying auth.0010_alter_group_name_max_length... OK
  Applying auth.0011_update_proxy_permissions... OK
  Applying auth.0012_alter_user_first_name_max_length... OK
  Applying sessions.0001_initial... OK
```

## Стан ресурсів Kubernetes

Під час перевірки всі 14 Pod у трьох просторах імен мали статус `Running`. Усі контейнери були готові, кількість перезапусків дорівнювала нулю.

### Jenkins

```text
$ kubectl get all -n jenkins
NAME            READY   STATUS    RESTARTS   AGE
pod/jenkins-0   2/2     Running   0          163m

NAME                    TYPE        CLUSTER-IP      EXTERNAL-IP   PORT(S)     AGE
service/jenkins         ClusterIP   172.20.108.29   <none>        8080/TCP    163m
service/jenkins-agent   ClusterIP   172.20.55.207   <none>        50000/TCP   163m

NAME                       READY   AGE
statefulset.apps/jenkins   1/1     163m
```

### Argo CD

```text
$ kubectl get all -n argocd
NAME                                                           READY   STATUS    RESTARTS   AGE
pod/argo-cd-argocd-application-controller-0                    1/1     Running   0          163m
pod/argo-cd-argocd-applicationset-controller-bdcc8f8d5-bn7dt   1/1     Running   0          163m
pod/argo-cd-argocd-dex-server-77fc787847-xlbfk                 1/1     Running   0          163m
pod/argo-cd-argocd-notifications-controller-56f9b889f6-tthf4   1/1     Running   0          163m
pod/argo-cd-argocd-redis-74459b476f-sbgvn                      1/1     Running   0          163m
pod/argo-cd-argocd-repo-server-55bc5bffb-vlq5n                 1/1     Running   0          163m
pod/argo-cd-argocd-server-6949fb7c45-n4jzg                     1/1     Running   0          163m

NAME                                               TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)             AGE
service/argo-cd-argocd-applicationset-controller   ClusterIP   172.20.19.166    <none>        7000/TCP            163m
service/argo-cd-argocd-dex-server                  ClusterIP   172.20.225.112   <none>        5556/TCP,5557/TCP   163m
service/argo-cd-argocd-redis                       ClusterIP   172.20.5.90      <none>        6379/TCP            163m
service/argo-cd-argocd-repo-server                 ClusterIP   172.20.20.25     <none>        8081/TCP            163m
service/argo-cd-argocd-server                      ClusterIP   172.20.140.88    <none>        80/TCP,443/TCP      163m

NAME                                                       READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/argo-cd-argocd-applicationset-controller   1/1     1            1           163m
deployment.apps/argo-cd-argocd-dex-server                  1/1     1            1           163m
deployment.apps/argo-cd-argocd-notifications-controller    1/1     1            1           163m
deployment.apps/argo-cd-argocd-redis                       1/1     1            1           163m
deployment.apps/argo-cd-argocd-repo-server                 1/1     1            1           163m
deployment.apps/argo-cd-argocd-server                      1/1     1            1           163m

NAME                                                                 DESIRED   CURRENT   READY   AGE
replicaset.apps/argo-cd-argocd-applicationset-controller-bdcc8f8d5   1         1         1       163m
replicaset.apps/argo-cd-argocd-dex-server-77fc787847                 1         1         1       163m
replicaset.apps/argo-cd-argocd-notifications-controller-56f9b889f6   1         1         1       163m
replicaset.apps/argo-cd-argocd-redis-74459b476f                      1         1         1       163m
replicaset.apps/argo-cd-argocd-repo-server-55bc5bffb                 1         1         1       163m
replicaset.apps/argo-cd-argocd-server-6949fb7c45                     1         1         1       163m

NAME                                                     READY   AGE
statefulset.apps/argo-cd-argocd-application-controller   1/1     163m
```

### Prometheus і Grafana

```text
$ kubectl get all -n monitoring
NAME                                                       READY   STATUS    RESTARTS   AGE
pod/grafana-6bfcff48ff-g2jhm                               3/3     Running   0          161m
pod/monitoring-kube-prometheus-operator-664d7698b8-2jznw   1/1     Running   0          161m
pod/monitoring-kube-state-metrics-ff7ff689b-wbb6s          1/1     Running   0          161m
pod/monitoring-prometheus-node-exporter-blngl              1/1     Running   0          161m
pod/monitoring-prometheus-node-exporter-ss6s4              1/1     Running   0          161m
pod/prometheus-monitoring-kube-prometheus-prometheus-0     2/2     Running   0          161m

NAME                                            TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)             AGE
service/grafana                                 ClusterIP   172.20.142.141   <none>        80/TCP              161m
service/monitoring-kube-prometheus-operator     ClusterIP   172.20.133.196   <none>        443/TCP             161m
service/monitoring-kube-prometheus-prometheus   ClusterIP   172.20.153.177   <none>        9090/TCP,8080/TCP   161m
service/monitoring-kube-state-metrics           ClusterIP   172.20.9.38      <none>        8080/TCP            161m
service/monitoring-prometheus-node-exporter     ClusterIP   172.20.129.54    <none>        9100/TCP            161m
service/prometheus-operated                     ClusterIP   None             <none>        9090/TCP            161m

NAME                                                 DESIRED   CURRENT   READY   UP-TO-DATE   AVAILABLE   NODE SELECTOR            AGE
daemonset.apps/monitoring-prometheus-node-exporter   2         2         2       2            2           kubernetes.io/os=linux   161m

NAME                                                  READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/grafana                               1/1     1            1           161m
deployment.apps/monitoring-kube-prometheus-operator   1/1     1            1           161m
deployment.apps/monitoring-kube-state-metrics         1/1     1            1           161m

NAME                                                             DESIRED   CURRENT   READY   AGE
replicaset.apps/grafana-6bfcff48ff                               1         1         1       161m
replicaset.apps/monitoring-kube-prometheus-operator-664d7698b8   1         1         1       161m
replicaset.apps/monitoring-kube-state-metrics-ff7ff689b          1         1         1       161m

NAME                                                                READY   AGE
statefulset.apps/prometheus-monitoring-kube-prometheus-prometheus   1/1     161m
```
