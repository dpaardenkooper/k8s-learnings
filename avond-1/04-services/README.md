# Lab 04: Services

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je koppelt de frontend aan de API met een ClusterIP-service, debugt een service via endpoints en DNS, en ziet wat een LoadBalancer-service in Azure doet |
| **CKA-domein** | Services & Networking, Troubleshooting |
| **Startsituatie** | Deployments `api` en `frontend`, Secret `db`, Job `seed` en CronJob `rapportage`. Achterstand? `./setup.sh 04` |

> **Denkvraag vooraf**
> Een Service heeft geen eigen proces: hij is een vast IP-adres plus een selector. Hoe weet een Service naar welke pods hij verkeer moet sturen? En wat gebeurt er als de selector van een Service naar een label wijst dat geen enkele pod heeft?

## Opdracht 1: ClusterIP voor de API (3 min)

Maak een Service `api` van het type ClusterIP op poort `9898` voor de Deployment `api`:

```bash
kubectl expose deployment api --port=9898 --target-port=9898 --dry-run=client -o yaml
```

Bekijk de YAML. Welke selector neemt `expose` over? Pas de Service toe en bekijk de endpoints:

```bash
kubectl expose deployment api --port=9898 --target-port=9898
kubectl get svc api
kubectl get endpointslices -l kubernetes.io/service-name=api
kubectl get pods -l app=webshop-api -o wide     # vergelijk de IP's
```

## Opdracht 2: Testen met een debug-pod (2 min)

Test de API vanuit een tijdelijke pod. Gebruik de **DNS-naam** van de Service, niet het IP:

```bash
kubectl run tmp --rm -it --restart=Never --image=busybox:1.36 -- sh
# in de pod:
nslookup api
nslookup api.webshop.svc.cluster.local
wget -qO- http://api:9898/api/info
exit
```

> **Denkvraag:** voer `wget -qO- http://api:9898/api/info` een paar keer uit en kijk naar `hostname`. Wie verdeelt de requests over de API-pods?

## Opdracht 3: Een Service zonder endpoints (3 min)

Een collega heeft de Service voor de frontend al gemaakt: [`frontend-service.yaml`](frontend-service.yaml). Pas hem toe en test hem:

```bash
kubectl apply -f frontend-service.yaml
kubectl run tmp --rm -it --restart=Never --image=busybox:1.36 -- wget -qO- -T 3 http://frontend/api/info
```

Het werkt niet. Zoek de oorzaak, herstel `frontend-service.yaml` en pas hem opnieuw toe. Begin bij:

```bash
kubectl get endpointslices -l kubernetes.io/service-name=frontend
kubectl describe svc frontend
kubectl get pods --show-labels
```

Als het werkt, geeft `http://frontend/api/info` de API-informatie terug: de frontend stuurt `/api/` door naar de Service `api`.

## Opdracht 4: LoadBalancer in Azure (2 min)

Maak tijdelijk een tweede Service voor de frontend, van het type LoadBalancer:

```bash
kubectl expose deployment frontend --name=frontend-lb --type=LoadBalancer --port=80 --target-port=8080
kubectl get svc frontend-lb -w     # wacht op EXTERNAL-IP, dan Ctrl+C
curl http://<EXTERNAL-IP>/
```

Open het adres ook in je browser. Zie je de Webshop met de API-versie?

> **Denkvraag:** Azure heeft nu een publiek IP en een regel op een load balancer voor je gemaakt. Wat als je 20 applicaties hebt? En hoe zou je HTTPS en meerdere hostnamen regelen? (Antwoord: lab 05.)

Verwijder de LoadBalancer-service weer: `kubectl delete svc frontend-lb`.

<details>
<summary>Hint 1</summary>

`kubectl expose` neemt de selector over uit de Deployment. De `--port` is de poort van de Service, `--target-port` de poort van de container.
</details>

<details>
<summary>Hint 2</summary>

Lege endpoints betekenen bijna altijd: de selector van de Service past niet bij de labels van de pods. Vergelijk `kubectl get svc frontend -o jsonpath='{.spec.selector}'` met `kubectl get pods --show-labels`.
</details>

<details>
<summary>Hint 3</summary>

Pas in `frontend-service.yaml` de selector aan naar `app: webshop-frontend` en draai `kubectl apply -f frontend-service.yaml`. De eindstand staat in [`../webshop/21-frontend-service.yaml`](../webshop/21-frontend-service.yaml).
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 04
```

## Extra uitdaging

- Maak een **headless** service `api-headless` voor de API (`clusterIP: None`). Wat geeft `nslookup api-headless` terug, vergeleken met `nslookup api`? Waarom gebruikt een StatefulSet een headless service?
- Maak een NodePort-service voor de frontend. Waarom kun je die op AKS niet zomaar vanaf internet bereiken? (tip: `kubectl get nodes -o wide`, kolom EXTERNAL-IP)
- Waar wordt een Service eigenlijk "uitgevoerd"? Bekijk `kubectl get pods -n kube-system -l k8s-app=cilium`. Op AKS met Cilium is er geen kube-proxy: zoek op wat Cilium daarvoor in de plaats doet.

[Uitwerking](../uitwerkingen/04-services.md) (na de nabespreking)
