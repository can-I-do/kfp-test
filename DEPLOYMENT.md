# KFP Standalone – Deployment-Anleitung (Rancher / Nexus)

## Voraussetzungen

- Kubernetes ≥ 1.27 (Rancher-verwaltet)
- Argo Workflows bereits im Ziel-Namespace installiert
- Externe PostgreSQL-Instanz (≥ 13)
- Externe S3-kompatible Object-Storage
- Zugriff auf Nexus-Registry (Images gespiegelt – siehe NOTES.txt)
- `helm` ≥ 3.12

---

## 1. Namespace anlegen

```bash
kubectl create namespace kubeflow-pipelines
```

---

## 2. Values anpassen

Kopiere `values.yaml` und passe **mindestens** folgende Felder an:

```yaml
global:
  imageRegistry: "nexus.dein-unternehmen.de"   # ← Nexus-URL

imagePullSecrets:
  - name: nexus-pull-secret                      # ← muss bereits existieren

postgresql:
  host: "postgres.intern.dein-unternehmen.de"
  username: "kfp"
  password: "DEIN_SICHERES_PASSWORT"

objectStore:
  host: "s3.intern.dein-unternehmen.de"
  bucket: "kubeflow-pipelines"
  accessKey: "DEIN_ACCESS_KEY"
  secretKey: "DEIN_SECRET_KEY"

auth:
  userIdHeader: "kubeflow-userid"               # ← Header, den oauth2-proxy setzt
```

---

## 3. CRD-Konflikt mit alter Installation prüfen

Falls die alte KFP-Installation noch CRDs im Cluster hat:

```bash
kubectl get crd | grep kubeflow
```

Falls vorhanden und Helm diese übernehmen soll:
```bash
for crd in scheduledworkflows.kubeflow.org viewers.kubeflow.org \
            pipelines.pipelines.kubeflow.org pipelineversions.pipelines.kubeflow.org; do
  kubectl annotate crd $crd \
    meta.helm.sh/release-name=kfp-v2 \
    meta.helm.sh/release-namespace=kubeflow-pipelines \
    --overwrite
  kubectl label crd $crd app.kubernetes.io/managed-by=Helm --overwrite
done
```

Alternativ in `values.yaml` setzen: `crds.install: false`

---

## 4. Argo-ConfigMap sichern (vor dem ersten Deployment)

```bash
kubectl get cm workflow-controller-configmap \
  -n kubeflow-pipelines \
  -o yaml > argo-cm-backup.yaml
```

---

## 5. Deployment

```bash
helm upgrade --install kfp-v2 ./kfp-standalone \
  --namespace kubeflow-pipelines \
  --values meine-values.yaml \
  --create-namespace \
  --wait \
  --timeout 10m
```

---

## 6. Webhook caBundle setzen (nach erstem Deployment)

Da Helm das Zertifikat generiert, muss der caBundle manuell in den Webhook eingetragen werden:

```bash
CA=$(kubectl get secret webhook-server-tls \
  -n kubeflow-pipelines \
  -o jsonpath='{.data.ca\.crt}')

kubectl patch mutatingwebhookconfiguration kubeflow-pipelines-cache-webhook \
  --type='json' \
  -p="[{\"op\":\"replace\",\"path\":\"/webhooks/0/clientConfig/caBundle\",\"value\":\"${CA}\"}]"
```

> **Alternative:** `cache.certManager.enabled=true` setzen (wenn cert-manager installiert)

---

## 7. Argo-Controller neu starten

```bash
kubectl rollout restart deployment/workflow-controller -n kubeflow-pipelines
```

---

## 8. Status prüfen

```bash
# Alle KFP-Pods sollten Running sein
kubectl get pods -n kubeflow-pipelines

# Schnelltest der API
kubectl port-forward svc/ml-pipeline 8888:8888 -n kubeflow-pipelines &
curl http://localhost:8888/apis/v1beta1/healthz
```

---

## 9. SDK-Konfiguration (Python)

```python
import kfp

client = kfp.Client(
    host="http://ml-pipeline.kubeflow-pipelines.svc.cluster.local:8888",
    # oder via Ingress:
    # host="https://kfp.dein-unternehmen.de",
    # existing_token="DEIN_OIDC_TOKEN"
)
print(client.list_pipelines())
```

---

## Bekannte Einschränkungen

| Thema | Status | Workaround |
|---|---|---|
| Profile-Controller (per-User-NS) | Deaktiviert (braucht metacontroller) | `profileController.enabled=true` nach metacontroller-Install |
| Webhook caBundle | Manuell nach Deploy | Schritt 6 ausführen oder cert-manager nutzen |
| CRD-Konflikte alte Installation | Manuell | Schritt 3 ausführen |
| Argo-ConfigMap | Wird überschrieben | Backup (Schritt 4), `argoWorkflows.manageConfigMap: false` |
