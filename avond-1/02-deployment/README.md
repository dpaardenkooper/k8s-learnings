# Lab 02: Van pod naar Deployment, rollout en rollback

| | |
|---|---|
| **Tijd** | 15 minuten |
| **Doel** | Je zet de API om naar een Deployment, ziet self-healing in actie, rolt een nieuwe versie uit en draait een mislukte uitrol terug |
| **CKA-domein** | Workloads & Scheduling |
| **Startsituatie** | Namespace `webshop`, eventueel de pod `api` uit lab 01. Achterstand? `./setup.sh 02` |

> **Denkvraag vooraf**
> Je rolt straks een versie uit met een image-tag die niet bestaat. De Deployment heeft 3 replicas en de standaard `RollingUpdate`-strategie (`maxUnavailable: 25%`, `maxSurge: 25%`). Hoeveel pods van de oude versie blijven er draaien? Blijft de API bereikbaar?

## Opdracht 1: Deployment maken (5 min)

Verwijder de losse pod uit lab 01:

```bash
kubectl delete pod api --ignore-not-found
```

Maak in namespace `webshop` een Deployment met de naam `api`:
- image `ghcr.io/stefanprodan/podinfo:6.16.0`, containerpoort `9898`
- 3 replicas
- labels op de pods: `app: webshop-api` en `tier: backend`
- resources: requests `cpu: 100m`, `memory: 64Mi`; limits `cpu: 500m`, `memory: 128Mi`
- een readinessProbe (HTTP GET `/readyz` op poort 9898) en een livenessProbe (HTTP GET `/healthz` op poort 9898)

Begin met een gegenereerde basis en vul die aan:

```bash
cd ~/k8s-learnings/avond-1/02-deployment
kubectl create deployment api --image=ghcr.io/stefanprodan/podinfo:6.16.0 \
  --replicas=3 --port=9898 --dry-run=client -o yaml > api.yaml
```

> **Let op:** `kubectl create deployment` zet het label `app: api`. Jij wilt `app: webshop-api`. Waar moet je dat aanpassen? (Er zijn drie plekken, en twee ervan moeten precies gelijk zijn.)

```bash
kubectl apply -f api.yaml
kubectl get deploy,rs,pods -l app=webshop-api
```

## Opdracht 2: Self-healing (2 min)

Open een tweede Cloud Shell-tab (het icoon met het plusje) en kijk mee:

```bash
kubectl get pods -l app=webshop-api -w
```

Verwijder in je eerste tab een pod en kijk wat er gebeurt:

```bash
kubectl delete pod $(kubectl get pod -l app=webshop-api -o name | head -1)
```

> **Denkvraag:** welk object heeft de nieuwe pod gemaakt: de Deployment of de ReplicaSet? Hoe zie je dat? (tip: `kubectl describe pod` en zoek `Controlled By`)

## Opdracht 3: Nieuwe versie uitrollen (4 min)

Rol versie 6.17.0 uit en leg vast waarom:

```bash
kubectl set image deployment/api podinfo=ghcr.io/stefanprodan/podinfo:6.17.0
kubectl annotate deployment/api kubernetes.io/change-cause="API naar 6.17.0"
kubectl rollout status deployment/api
kubectl rollout history deployment/api
kubectl get rs -l app=webshop-api
```

Werkt `set image` niet? Controleer de naam van de container in je YAML: `kubectl get deploy api -o jsonpath='{.spec.template.spec.containers[*].name}'`.

## Opdracht 4: Mislukte uitrol en rollback (4 min)

Een collega rolt per ongeluk een versie uit die niet bestaat:

```bash
kubectl set image deployment/api podinfo=ghcr.io/stefanprodan/podinfo:6.99.0
kubectl annotate deployment/api kubernetes.io/change-cause="API naar 6.99.0 (typfout)" --overwrite
kubectl rollout status deployment/api --timeout=60s
kubectl get pods -l app=webshop-api
```

Vergelijk met je antwoord op de denkvraag. Zoek de oorzaak met `kubectl describe pod <nieuwe pod>` en draai dan terug:

```bash
kubectl rollout undo deployment/api
kubectl rollout status deployment/api
kubectl rollout history deployment/api
```

## Opdracht 5: De frontend erbij (1 min)

De frontend staat klaar in [`frontend.yaml`](frontend.yaml): een ConfigMap met de nginx-configuratie en de HTML, en een Deployment die die ConfigMap als bestanden in de container zet.

```bash
kubectl apply -f frontend.yaml
kubectl get deploy,pods -l app=webshop-frontend
```

Lees het bestand. Waar wordt de ConfigMap in de container gezet, en waarom staat er `subPath`?

<details>
<summary>Hint 1</summary>

De drie plekken met labels in een Deployment: `metadata.labels` (van de Deployment zelf), `spec.selector.matchLabels` en `spec.template.metadata.labels`. De laatste twee moeten bij elkaar passen.
</details>

<details>
<summary>Hint 2</summary>

Een probe kun je niet met `kubectl create` maken. Zoek op kubernetes.io naar "Configure Liveness, Readiness and Startup Probes" en kopieer het `httpGet`-voorbeeld. Let op de inspringing: probes en `resources` staan op hetzelfde niveau als `image`.
</details>

<details>
<summary>Hint 3</summary>

De container heet na `kubectl create deployment` standaard `podinfo` (afgeleid van de image-naam). Daarom werkt `kubectl set image deployment/api podinfo=...`. Een volledige uitwerking staat in [uitwerkingen/02-deployment.md](../uitwerkingen/02-deployment.md).
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 02
```

## Extra uitdaging

- Zet in je Deployment `maxUnavailable: 0` en `maxSurge: 1` en rol opnieuw 6.17.0 uit terwijl je meekijkt met `-w`. Wat is het verschil in volgorde?
- Ga terug naar een specifieke revisie: `kubectl rollout undo deployment/api --to-revision=1`. Welke versie draait er nu?
- Wat gebeurt er als je de ConfigMap `frontend` aanpast? Ziet nginx de wijziging direct? (tip: `subPath` en `kubectl rollout restart`)

[Uitwerking](../uitwerkingen/02-deployment.md) (na de nabespreking)
