# Uitwerking lab 08: Scaling

## Denkvraag: hoeveel replicas wil de HPA?

Drie pods gebruiken samen 600m, dus gemiddeld 200m per pod. Ten opzichte van de request van 100m is dat **200%**.

`gewenst = ceil(3 * 200 / 50) = ceil(12) = 12`, maar `maxReplicas` is 8. De HPA gaat dus naar **8**.

## Oplossing

```bash
kubectl autoscale deployment api --min=2 --max=8 --cpu=50%
```

Declaratief: [`../webshop/70-hpa.yaml`](../webshop/70-hpa.yaml).

Let op: in oudere kubectl-versies heette de optie `--cpu-percent=50`. Die is vervangen door `--cpu=50%`.

## NetworkPolicy voor de load generator

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: api-from-loadtest
  namespace: webshop
spec:
  podSelector:
    matchLabels:
      app: webshop-api
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: loadtest
    ports:
    - port: 9898
```

Zonder deze policy komt er geen verkeer aan, blijft het CPU-gebruik laag en schaalt de HPA niet. Een mooie herhaling van lab 06.

## Denkvraag: waarom duurt afschalen 5 minuten?

`scaleDown.stabilizationWindowSeconds` is standaard 300. De HPA kijkt naar de hoogste aanbeveling van de afgelopen 5 minuten. Zo voorkom je *flapping*: steeds op- en afschalen bij een grillige belasting, met telkens koude pods die nog moeten opwarmen. Opschalen gebeurt direct (window 0), want te weinig capaciteit is erger dan te veel.

## Valkuilen

| Symptoom | Oorzaak |
|---|---|
| TARGETS `<unknown>/50%` | Geen `resources.requests.cpu` in de Deployment, of metrics-server nog niet klaar |
| Pods blijven `Pending` | Nodes vol (`Insufficient cpu`). Requests van alle pods tellen, ook als ze niets doen |
| HPA en `kubectl apply` vechten | `replicas: 3` in het manifest zet het aantal steeds terug. Laat `replicas` weg uit het manifest zodra er een HPA is |

## Extra uitdaging

```yaml
spec:
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 60
```

Cluster autoscaler: de HPA maakt pods, de cluster autoscaler ziet pods die `Pending` zijn door gebrek aan ruimte en voegt een node toe. Een nieuwe AKS-node is na 2 tot 4 minuten beschikbaar.
