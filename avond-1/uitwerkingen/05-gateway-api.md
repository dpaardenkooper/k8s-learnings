# Uitwerking lab 05: Gateway API

## Denkvraag: wat moet er draaien, en hoeveel IP's?

Er moet een **controller** draaien die Gateway-objecten "uitvoert": hier Envoy Gateway. Voor elke Gateway maakt die controller een Envoy-proxy (Deployment) plus een Service van het type LoadBalancer in `envoy-gateway-system`. Azure geeft die Service één publiek IP.

Tien HTTPRoutes aan één Gateway kosten dus nog steeds **één** publiek IP. Elke extra *Gateway* kost een extra IP (zie lab 09).

## Oplossing

Zie [`../webshop/50-gateway.yaml`](../webshop/50-gateway.yaml):

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: eg
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: webshop
  namespace: webshop
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: webshop
  namespace: webshop
spec:
  parentRefs:
  - name: webshop
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: frontend
      port: 80
```

## Veelvoorkomende fouten

| Symptoom | Oorzaak |
|---|---|
| Gateway blijft `PROGRAMMED Unknown` | Envoy Gateway niet geïnstalleerd, of `gatewayClassName` klopt niet |
| Gateway `Programmed` maar geen adres | Azure maakt het publieke IP nog aan (1 tot 2 minuten) |
| HTTPRoute `Accepted False`, reden `NotAllowedByListeners` | Route in een andere namespace dan de Gateway; standaard staat een listener alleen routes uit dezelfde namespace toe (`allowedRoutes.namespaces.from: Same`) |
| HTTPRoute `ResolvedRefs False`, reden `BackendNotFound` | Naam of poort van de Service klopt niet |
| `curl` geeft 404 | Geen enkele regel matcht: kijk naar `hostnames` en `path` |

## Ingress versus Gateway API

| | Ingress | Gateway API |
|---|---|---|
| Rollen | Eén object voor alles | Gescheiden: GatewayClass, Gateway, HTTPRoute |
| Extra functies | Annotations, per controller anders | In de spec: header-matching, gewichten, redirects, rewrites |
| Protocollen | Alleen HTTP(S) | HTTP, gRPC, TLS, TCP, UDP |
| Status | Bevroren (geen nieuwe functies) | Actief ontwikkeld, de standaard |

## Extra uitdaging

Tweede route en canary (vervangt de `rules` in de HTTPRoute):

```yaml
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /api
    backendRefs:
    - name: api
      port: 9898
      weight: 90
    - name: api-v2
      port: 9898
      weight: 10
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: frontend
      port: 80
```

Bij meerdere matches wint de **langste** pad-prefix, dus `/api` gaat voor `/`, ongeacht de volgorde in de YAML.

Let op: na lab 06 werkt de route rechtstreeks naar de API alleen als `api-from-frontend` ook verkeer uit `envoy-gateway-system` toestaat.

Met `hostnames: ["webshop.example.com"]` geeft een request zonder die Host-header een 404 van Envoy.
