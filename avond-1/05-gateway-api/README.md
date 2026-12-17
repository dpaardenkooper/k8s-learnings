# Lab 05: De Webshop naar buiten met Gateway API

| | |
|---|---|
| **Tijd** | 15 minuten |
| **Doel** | Je installeert een Gateway-controller met Helm en brengt de Webshop via één publiek IP naar buiten met een Gateway en een HTTPRoute |
| **CKA-domein** | Services & Networking (Gateway API en Ingress), Cluster Architecture (Helm) |
| **Startsituatie** | De Webshop met Services `api`, `frontend` en `db`. Achterstand? `./setup.sh 05` |

## Achtergrond in het kort

Gateway API is de opvolger van Ingress. De verantwoordelijkheden zijn opgesplitst over drie objecten:

| Object | Wie beheert het | Wat staat erin |
|---|---|---|
| `GatewayClass` | Clusterbeheerder | Welke controller (hier: Envoy Gateway) |
| `Gateway` | Platformteam | Op welke poort en hostnaam luisteren we, welke namespaces mogen routes koppelen |
| `HTTPRoute` | Applicatieteam | Welk pad of welke host gaat naar welke Service |

[`ingress-ter-vergelijking.yaml`](ingress-ter-vergelijking.yaml) laat zien hoe hetzelfde eruitzag met een Ingress. Die kom je in bestaande omgevingen nog vaak tegen.

> **Denkvraag vooraf**
> Een Gateway-object is alleen een beschrijving. Wat moet er nog meer in je cluster draaien voordat er echt verkeer binnenkomt? En hoeveel publieke IP's verwacht je in Azure te zien als je straks tien HTTPRoutes aan één Gateway koppelt?

## Opdracht 1: Envoy Gateway installeren met Helm (4 min)

Helm is de pakketbeheerder voor Kubernetes. Een *chart* is een pakket met templates, een *release* is een geïnstalleerde chart.

```bash
helm version
helm install eg oci://docker.io/envoyproxy/gateway-helm \
  --version v1.10.1 \
  --namespace envoy-gateway-system --create-namespace
kubectl wait --timeout=5m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available
```

Kijk wat er is geïnstalleerd:

```bash
helm list -A
kubectl get pods -n envoy-gateway-system
kubectl get crd | grep gateway.networking.k8s.io
kubectl api-resources --api-group=gateway.networking.k8s.io
```

## Opdracht 2: GatewayClass en Gateway (4 min)

Maak een GatewayClass `eg` die naar de Envoy Gateway-controller wijst (`controllerName: gateway.envoyproxy.io/gatewayclass-controller`).

Maak in namespace `webshop` een Gateway `webshop`:
- `gatewayClassName: eg`
- één listener met de naam `http`, protocol `HTTP`, poort `80`

Gateway API-objecten kun je niet met `kubectl create` maken. Gebruik de voorbeelden op [kubernetes.io/docs/concepts/services-networking/gateway](https://kubernetes.io/docs/concepts/services-networking/gateway/).

```bash
cd ~/k8s-learnings/avond-1/05-gateway-api
vi gateway.yaml        # of: code gateway.yaml
kubectl apply -f gateway.yaml
kubectl get gatewayclass
kubectl get gateway webshop -w     # wacht tot PROGRAMMED True is en er een ADDRESS staat
```

Wat is er in de achtergrond gebeurd?

```bash
kubectl get pods,svc -n envoy-gateway-system
```

## Opdracht 3: HTTPRoute (4 min)

Maak in namespace `webshop` een HTTPRoute `webshop` die:
- aan de Gateway `webshop` hangt (`parentRefs`)
- alle verkeer met pad-prefix `/` naar de Service `frontend` op poort 80 stuurt

```bash
kubectl apply -f httproute.yaml
kubectl describe httproute webshop      # kijk bij Status > Parents > Conditions
GW=$(kubectl get gateway webshop -o jsonpath='{.status.addresses[0].value}')
echo "http://$GW/"
curl -s http://$GW/ | head -5
curl -s http://$GW/api/info
```

Open `http://<adres>/` in je browser.

<details>
<summary>Hint 1</summary>

Een Gateway zonder controller blijft op `PROGRAMMED Unknown` staan. Kijk met `kubectl describe gateway webshop` naar de conditions, en controleer dat `gatewayClassName` precies gelijk is aan de naam van je GatewayClass.
</details>

<details>
<summary>Hint 2</summary>

`kubectl explain httproute.spec.rules.backendRefs` en `kubectl explain gateway.spec.listeners` werken ook voor Gateway API, omdat de CRD's een schema hebben.
</details>

<details>
<summary>Hint 3</summary>

De eindstand staat in [`../webshop/50-gateway.yaml`](../webshop/50-gateway.yaml). Je kunt hem ook in één keer toepassen: `kubectl apply -f ../webshop/50-gateway.yaml`.
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 05
```

## Extra uitdaging

- **Tweede route:** voeg aan je HTTPRoute een regel toe die `/api` direct naar de Service `api` op poort 9898 stuurt, dus zonder via de frontend te gaan. Welke regel wint als een pad met beide matcht?
- **Canary-release:** maak een tweede Deployment `api-v2` met podinfo `6.17.0` en label `app: webshop-api-v2`, plus een Service `api-v2`. Stuur met `weight` 90% van het `/api`-verkeer naar `api` en 10% naar `api-v2`. Test met `for i in $(seq 20); do curl -s http://$GW/api/info | grep version; done`.
- **Hostnaam:** zet `hostnames: ["webshop.example.com"]` in de HTTPRoute en test met `curl -H "Host: webshop.example.com" http://$GW/`. Wat geeft een request zonder die header?

[Uitwerking](../uitwerkingen/05-gateway-api.md) (na de nabespreking)
