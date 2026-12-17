# Uitwerking lab 06: Network policies

## Denkvraag: wat werkt er na default-deny-ingress?

Niets dat *binnenkomt* bij een pod in `webshop`:
- de website via de Gateway: **kapot** (Envoy mag niet meer naar de frontend)
- de frontend naar de API: **kapot**
- de debug-pod naar de API: **kapot**

Wat wél blijft werken: al het **uitgaande** verkeer (de policy heeft alleen `policyTypes: [Ingress]`), en dus ook DNS. CoreDNS draait in `kube-system`, waar geen policy geldt.

## Oplossing

Zie [`../webshop/60-networkpolicy.yaml`](../webshop/60-networkpolicy.yaml). De kern:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: webshop
spec:
  podSelector: {}            # alle pods in de namespace
  policyTypes:
  - Ingress                  # en geen ingress-regels: niets mag binnen
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: frontend-from-gateway
  namespace: webshop
spec:
  podSelector:
    matchLabels:
      app: webshop-frontend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: envoy-gateway-system
    ports:
    - port: 8080             # de containerpoort, niet de Service-poort 80
```

`api-from-frontend` en `db-from-batch` volgen hetzelfde patroon met een `podSelector` onder `from`.

## Valkuilen

| Fout | Gevolg |
|---|---|
| Poort 80 (Service-poort) in plaats van 8080 (containerpoort) | Policies werken op het pod-niveau, na de vertaling door de Service. Poort 80 komt bij de pod nooit aan |
| `namespaceSelector` en `podSelector` als twee aparte items (twee streepjes) | Betekent "uit die namespace **of** pods met dat label in de eigen namespace". Eén item zonder tweede streepje betekent **en** |
| Policy in de verkeerde namespace | Een NetworkPolicy geldt alleen voor pods in zijn eigen namespace |

## Denkvraag: hoe kom je met de debug-pod toch bij de API?

```bash
kubectl label pod debug app=webshop-frontend
```

Wie labels mag zetten op pods in deze namespace, kan zich voordoen als frontend. NetworkPolicies op labels zijn dus zo sterk als je RBAC (wie mag pods maken en labelen). Daar komen we op avond 4 op terug, met onder andere Cilium-identiteiten en ServiceAccounts.

## Extra uitdaging

Default-deny-egress plus DNS:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-egress
  namespace: webshop
spec:
  podSelector: {}
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
      podSelector:
        matchLabels:
          k8s-app: kube-dns
    ports:
    - port: 53
      protocol: UDP
    - port: 53
      protocol: TCP
```

Daarna zijn er egress-regels nodig voor frontend naar API (9898) en batch naar database (5432).

De route `/api` rechtstreeks naar de API (extra uit lab 05) werkt niet meer, omdat `api-from-frontend` alleen de frontend toelaat. Voeg aan die policy een tweede `from`-item toe met de `namespaceSelector` voor `envoy-gateway-system`.

Een "deny alleen de debug-pod"-regel bestaat niet: policies zijn altijd *toestaan*. Je kunt alleen alles toestaan behalve wat je niet selecteert, bijvoorbeeld met `matchExpressions` en `operator: NotIn`.
