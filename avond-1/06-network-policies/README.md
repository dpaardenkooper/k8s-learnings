# Lab 06: Network policies

| | |
|---|---|
| **Tijd** | 10 minuten |
| **Doel** | Je zet al het inkomende verkeer in namespace `webshop` dicht en opent alleen de paden die de Webshop nodig heeft |
| **CKA-domein** | Services & Networking |
| **Startsituatie** | De Webshop bereikbaar via de Gateway. Achterstand? `./setup.sh 06` |

## Achtergrond in het kort

Zonder NetworkPolicy mag elke pod in het cluster met elke andere pod praten. Een NetworkPolicy selecteert pods (`podSelector`) en zegt welk verkeer er naar binnen (`ingress`) of naar buiten (`egress`) mag. Zodra een pod door minstens één policy geselecteerd wordt, is alles wat niet expliciet is toegestaan, verboden.

Kubernetes zelf dwingt policies niet af: dat doet de netwerkplugin. In je cluster is dat Cilium (`--network-dataplane cilium` in lab 00).

Het verkeer dat de Webshop nodig heeft:

```
envoy-gateway-system --> frontend:8080 --> api:9898
seed / rapportage (tier: batch) --> db:5432
```

> **Denkvraag vooraf**
> Je past straks als eerste een policy `default-deny-ingress` toe met `podSelector: {}`. Wat werkt er daarna nog: de website via de Gateway, de API vanuit de frontend, de rapportage naar de database? En werkt DNS nog?

## Opdracht 1: Nulmeting (1 min)

Start een debug-pod die blijft draaien, en kijk wat hij nu allemaal mag:

```bash
kubectl run debug --image=busybox:1.37 -- sleep 3600
kubectl wait --for=condition=Ready pod/debug
kubectl exec debug -- wget -qO- -T 3 http://api:9898/api/info | head -3
kubectl exec debug -- nc -zv -w 3 db 5432
```

Een willekeurige pod kan bij de API én bij de database. Dat willen we niet.

## Opdracht 2: Alles dicht (2 min)

Maak in namespace `webshop` een NetworkPolicy `default-deny-ingress` die voor alle pods al het inkomende verkeer blokkeert. Test daarna:

```bash
GW=$(kubectl get gateway webshop -o jsonpath='{.status.addresses[0].value}')
curl -s -m 5 http://$GW/ || echo "website onbereikbaar"
kubectl exec debug -- wget -qO- -T 3 http://api:9898/api/info || echo "api onbereikbaar"
```

Vergelijk met je antwoord op de denkvraag.

## Opdracht 3: Alleen wat nodig is (6 min)

Maak drie NetworkPolicies in namespace `webshop`:

1. `frontend-from-gateway`: pods met `app: webshop-frontend` accepteren verkeer op poort `8080`, alleen uit de namespace `envoy-gateway-system`
2. `api-from-frontend`: pods met `app: webshop-api` accepteren verkeer op poort `9898`, alleen van pods met `app: webshop-frontend`
3. `db-from-batch`: pods met `app: webshop-db` accepteren verkeer op poort `5432`, alleen van pods met `tier: batch`

Test na elke policy:

```bash
curl -s http://$GW/api/info | head -3                                   # moet werken
kubectl exec debug -- wget -qO- -T 3 http://api:9898/api/info           # moet falen
kubectl exec debug -- nc -zv -w 3 db 5432                               # moet falen
kubectl create job rapportage-netpol --from=cronjob/rapportage
kubectl logs job/rapportage-netpol -f                                   # moet werken
```

> **Denkvraag:** de debug-pod mag niet bij de API. Welk ene commando geeft de debug-pod toch toegang, zonder dat je een policy aanpast? Wat zegt dat over NetworkPolicies op basis van labels? (In avond 4 komen we hierop terug.)

<details>
<summary>Hint 1</summary>

Zoek op kubernetes.io naar "Network Policies" en kijk bij "Default policies". Daar staat `default-deny-ingress` letterlijk als voorbeeld.
</details>

<details>
<summary>Hint 2</summary>

Een namespace selecteer je op label. Elke namespace heeft automatisch het label `kubernetes.io/metadata.name: <naam>`. Controleer met `kubectl get ns envoy-gateway-system --show-labels`.
</details>

<details>
<summary>Hint 3</summary>

Let op het verschil tussen één `from`-item met een `namespaceSelector` *en* een `podSelector` (beide moeten kloppen) en twee losse items (een van beide moet kloppen). De eindstand staat in [`../webshop/60-networkpolicy.yaml`](../webshop/60-networkpolicy.yaml).
</details>

## Controle

```bash
cd ~/k8s-learnings/avond-1 && ./check.sh 06
```

## Extra uitdaging

- Maak een `default-deny-egress` voor de hele namespace. Wat breekt er direct? (tip: DNS naar `kube-dns` in `kube-system` op poort 53 UDP en TCP). Voeg de uitzonderingen toe tot de Webshop weer werkt.
- Heb je in lab 05 de extra route `/api` direct naar de API gemaakt? Werkt die nog? Waarom niet, en welke policy moet je aanpassen?
- Policies zijn additief: er bestaat geen "deny"-regel. Hoe zou je met deze kennis een policy schrijven die alleen de debug-pod buitensluit en de rest toelaat? Kan dat eigenlijk wel?

Ruim de debug-pod op: `kubectl delete pod debug`.

[Uitwerking](../uitwerkingen/06-network-policies.md) (na de nabespreking)
