# Uitwerking lab 04: Services

## Denkvraag: hoe vindt een Service zijn pods?

Via de **selector**. De control plane houdt in **EndpointSlices** bij welke pods (IP en poort) bij de selector passen *en Ready zijn*. Cilium (of op andere clusters kube-proxy) programmeert op elke node dat verkeer naar het ClusterIP naar een van die endpoints gaat.

Wijst de selector naar een label dat geen pod heeft, dan is de Service er wel (met een ClusterIP en een DNS-naam), maar zijn de endpoints leeg. Verbindingen krijgen dan een time-out of `connection refused`. Er is **geen** foutmelding of event: dat maakt deze fout zo verraderlijk.

## Oplossing

```bash
kubectl expose deployment api --port=9898 --target-port=9898
```

Of declaratief: [`../webshop/11-api-service.yaml`](../webshop/11-api-service.yaml).

## Denkvraag: wie verdeelt de requests?

De Service, uitgevoerd door Cilium op de node van de client. Er zit geen aparte load balancer-pod tussen. De verdeling is per **verbinding**, niet per request.

## Opdracht 3: Service zonder endpoints

```bash
kubectl get endpointslices -l kubernetes.io/service-name=frontend   # ENDPOINTS: <unset>
kubectl describe svc frontend                                       # Selector: app=frontend
kubectl get pods --show-labels                                      # app=webshop-frontend
```

De selector `app: frontend` past op geen enkele pod. Verander hem in `frontend-service.yaml` naar `app: webshop-frontend` en pas opnieuw toe. Eindstand: [`../webshop/21-frontend-service.yaml`](../webshop/21-frontend-service.yaml).

Vaste volgorde voor Service-problemen: **endpoints leeg? dan selector. Endpoints gevuld maar geen antwoord? dan targetPort of de applicatie zelf.**

## Denkvraag: LoadBalancer per applicatie?

Elke Service van het type LoadBalancer krijgt in Azure een eigen publiek IP en eigen regels. Bij 20 applicaties betekent dat 20 publieke IP's, 20 keer TLS regelen in elke applicatie, en geen centrale plek voor routing op pad of hostnaam. Een Gateway (of Ingress) geeft één ingang die op laag 7 (HTTP) routeert. Dat is lab 05.

## Extra uitdaging

- Headless service (`clusterIP: None`): `nslookup api-headless` geeft de **pod-IP's** terug in plaats van één ClusterIP. Een StatefulSet gebruikt dat om elke pod een vaste DNS-naam te geven (`db-0.db-headless`), zodat bijvoorbeeld een database-replica precies de primary kan vinden.
- NodePort op AKS: de nodes hebben geen publiek IP (EXTERNAL-IP is `<none>`) en zitten achter een NSG. NodePort is vooral nuttig op eigen hardware of als bouwsteen onder een LoadBalancer.
- Op AKS met Cilium is er geen `kube-proxy`. Cilium vervangt het met eBPF-programma's in de kernel (*kube-proxy replacement*).
