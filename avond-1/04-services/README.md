# Lab 04: Services

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je koppelt de frontend aan de API met een ClusterIP-service, debugt een service via endpoints en DNS, en ziet wat een LoadBalancer-service in Azure doet |
| **CKA-domein** | Services & Networking, Troubleshooting |
| **Startsituatie** | Deployments `api`, `frontend` en `db`, Service `db`, Job `seed`. Achterstand? `./setup.sh 04` |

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

## Opdracht 2: Service voor de frontend (2 min)

Maak een Service `frontend` op poort `80` die doorstuurt naar containerpoort `8080` van de frontend-pods.

Test de hele keten vanuit een tijdelijke pod. Gebruik de **DNS-naam** van de services, niet het IP:

```bash
kubectl run tmp --rm -it --restart=Never --image=busybox:1.37 -- sh
# in de pod:
nslookup api
nslookup frontend.webshop.svc.cluster.local
wget -qO- http://api:9898/api/info
wget -qO- http://frontend/api/info      # frontend stuurt /api/ door naar de API
exit
```

> **Denkvraag:** voer `wget -qO- http://frontend/api/info` een paar keer uit en kijk naar `hostname`. Wie verdeelt de requests over de API-pods?

## Opdracht 3: Kapotte service debuggen (3 min)

Maak met opzet een fout:

```bash
kubectl patch svc api -p '{"spec":{"selector":{"app":"webshop-apl"}}}'
kubectl run tmp --rm -it --restart=Never --image=busybox:1.37 -- wget -qO- -T 3 http://api:9898/api/info
```

Zoek de oorzaak alsof je niet weet wat er is veranderd. Begin bij `kubectl get endpointslices -l kubernetes.io/service-name=api` en `kubectl describe svc api`. Herstel de Service.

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

Lege endpoints betekenen bijna altijd: de selector van de Service past niet bij de labels van de pods. Vergelijk `kubectl get svc api -o jsonpath='{.spec.selector}'` met `kubectl get pods --show-labels`.
</details>

<details>
<summary>Hint 3</summary>

Herstel met `kubectl patch svc api -p '{"spec":{"selector":{"app":"webshop-api"}}}'` of met `kubectl apply -f ../webshop/11-api-service.yaml`.
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 04
```

## Extra uitdaging

- Maak een **headless** service `db-headless` voor de database (`clusterIP: None`). Wat geeft `nslookup db-headless` terug, vergeleken met `nslookup db`? Waarom gebruikt een StatefulSet een headless service?
- Maak een NodePort-service voor de frontend. Waarom kun je die op AKS niet zomaar vanaf internet bereiken? (tip: `kubectl get nodes -o wide`, kolom EXTERNAL-IP)
- Waar wordt een Service eigenlijk "uitgevoerd"? Bekijk `kubectl get pods -n kube-system -l k8s-app=cilium`. Op AKS met Cilium is er geen kube-proxy: zoek op wat Cilium daarvoor in de plaats doet.

[Uitwerking](../uitwerkingen/04-services.md) (na de nabespreking)
