# Uitwerking lab 02: Deployment, rollout en rollback

## Denkvraag: wat doet een rollout naar een niet-bestaande tag?

Met 3 replicas en de standaardwaarden (`maxSurge: 25%` wordt naar boven afgerond = 1, `maxUnavailable: 25%` wordt naar beneden afgerond = 0) maakt Kubernetes **één** nieuwe pod. Die blijft in `ErrImagePull` / `ImagePullBackOff` hangen en wordt nooit Ready. Omdat `maxUnavailable` 0 is, blijven **alle 3 de oude pods** draaien. De API blijft dus gewoon bereikbaar. `kubectl rollout status` blijft wachten en geeft na `progressDeadlineSeconds` (standaard 600 s) op.

## Opdracht 1: api.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: webshop
  labels:
    app: webshop-api            # 1: label van de Deployment zelf (vrij te kiezen)
spec:
  replicas: 3
  selector:
    matchLabels:
      app: webshop-api          # 2: welke pods horen bij deze Deployment ...
  template:
    metadata:
      labels:
        app: webshop-api        # 3: ... moet passen bij de labels van de pods
        tier: backend
    spec:
      containers:
      - name: podinfo
        image: ghcr.io/stefanprodan/podinfo:6.16.0
        ports:
        - containerPort: 9898
        readinessProbe:
          httpGet:
            path: /readyz
            port: 9898
        livenessProbe:
          httpGet:
            path: /healthz
            port: 9898
        resources:
          requests:
            cpu: 100m
            memory: 64Mi
          limits:
            cpu: 500m
            memory: 128Mi
```

Valkuilen:
- Alleen het label in `template` aanpassen en niet in `selector`: `selector does not match template labels`.
- Een bestaande Deployment met selector `app: api` aanpassen naar `app: webshop-api`: `field is immutable`. De selector kun je niet wijzigen. Verwijder de Deployment en maak hem opnieuw.

## Denkvraag: wie maakt de nieuwe pod?

De **ReplicaSet**. `kubectl describe pod` toont `Controlled By: ReplicaSet/api-<hash>`. De Deployment beheert ReplicaSets (één per versie), de ReplicaSet beheert pods. Daarom zie je na de rollout twee ReplicaSets: de oude op 0 replicas (voor een rollback), de nieuwe op 3.

## Opdracht 3 en 4: rollout en rollback

```bash
kubectl set image deployment/api podinfo=ghcr.io/stefanprodan/podinfo:6.17.0
kubectl annotate deployment/api kubernetes.io/change-cause="API naar 6.17.0"
kubectl rollout status deployment/api

kubectl set image deployment/api podinfo=ghcr.io/stefanprodan/podinfo:6.99.0
kubectl rollout status deployment/api --timeout=60s     # time-out
kubectl describe pod <nieuwe pod>                       # Events: manifest unknown / not found
kubectl rollout undo deployment/api
```

`kubectl rollout history` toont daarna revisie 1 (6.16.0), 3 (6.99.0) en 4 (6.17.0). Revisie 2 is "opgeschoven" naar 4: een rollback maakt geen nieuwe ReplicaSet, maar hergebruikt de oude en geeft die het volgende revisienummer.

Let op: `--record` bestaat niet meer. Gebruik de annotation `kubernetes.io/change-cause`.

## Opdracht 5: frontend

De ConfigMap `frontend` wordt als volume `config` gemount. Met `subPath` zet je één sleutel uit de ConfigMap als één bestand neer, zonder de rest van de map (`/etc/nginx/conf.d` of `/usr/share/nginx/html`) te overschrijven.

## Extra uitdaging

- Met `maxUnavailable: 0` en `maxSurge: 1` komt er steeds eerst een nieuwe pod bij die Ready moet zijn, voordat er een oude weggaat. Langzamer, maar je hebt nooit minder dan 3 pods.
- Een bestand dat met `subPath` gemount is, wordt **niet** bijgewerkt als de ConfigMap verandert. Na een wijziging: `kubectl rollout restart deployment/frontend`.
