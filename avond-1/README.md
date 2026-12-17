# Avond 1: Applicatie opbouw

**Doel van de avond:** je kunt de Webshop vanuit losse onderdelen opbouwen in je eigen AKS-cluster, en je begrijpt hoe verkeer en data door de applicatie lopen.

## Programma

| Tijd | Blok | Lab | Duur |
|---|---|---|---|
| 0:00 - 0:25 | Startopdracht | [00 Bouw je eigen AKS-cluster](00-startopdracht-aks/) | 25 min |
| 0:25 - 1:15 | Blok 1: YAML en workloads | [01 Zelf een Pod bouwen](01-yaml-en-pod/) | 10 min |
| | | [02 Van pod naar Deployment, rollout en rollback](02-deployment/) | 15 min |
| | | [03 Secrets (A) en Job en CronJob (B)](03-job-cronjob/) | 20 min |
| 1:15 - 2:05 | Blok 2: Services, exposure en netwerk | [04 Services](04-services/) | 10 min |
| | | [05 Gateway API](05-gateway-api/) | 15 min |
| | | [06 Network policies](06-network-policies/) | 10 min |
| 2:05 - 2:20 | Pauze | | |
| 2:20 - 3:10 | Blok 3: Storage en scaling | [07 Storage](07-storage/) | 15 min |
| | | [08 Scaling](08-scaling/) | 15 min |
| 3:10 - 3:40 | Afsluiter | [09 Usecase 2: Break & Fix](09-usecase2-break-fix/) | 30 min |
| 3:40 - 3:50 | Recap en vooruitblik | | |

De labtijden zijn de tijd om zelf te doen. De uitleg vooraf en de nabespreking staan in het deck.

## Zo werkt elk lab

Elk lab heeft dezelfde opbouw:

1. **Doel** en het CKA-domein dat het raakt
2. **Startsituatie**: wat er al in je cluster staat
3. **Denkvraag vooraf**: schrijf je antwoord op *voordat* je begint, en vergelijk het na afloop
4. **Opdracht**, geformuleerd zoals op het examen
5. **Hints** in drie niveaus. Klap pas open als je vastzit, en begin bij hint 1
6. **Controle**: met `./check.sh <lab>` zie je zelf of het klopt
7. **Extra uitdaging** voor wie klaar is

De uitwerkingen staan in [uitwerkingen/](uitwerkingen/). Kijk daar pas na de nabespreking.

## Werkafspraken (CKA-stijl)

- Werk zo veel mogelijk **imperatief** en laat kubectl de YAML voor je schrijven:
  ```bash
  kubectl create deployment api --image=nginx --dry-run=client -o yaml > api.yaml
  ```
- Gebruik alleen [kubernetes.io/docs](https://kubernetes.io/docs/) als naslag, net als op het examen.
- Zet deze alias en autocompletion aan in Cloud Shell (eenmalig):
  ```bash
  cat >> ~/.bashrc <<'EOF'
  alias k=kubectl
  source <(kubectl completion bash)
  complete -o default -F __start_kubectl k
  export do="--dry-run=client -o yaml"
  EOF
  source ~/.bashrc
  ```
  Daarna kun je `k create deployment api --image=nginx $do` typen.

## Vastgelopen? Opnieuw beginnen kan altijd

Met `setup.sh` zet je je cluster in de startsituatie van een lab, zodat je altijd mee kunt doen:

```bash
cd ~/k8s-learnings/avond-1
./setup.sh 05      # alles wat je nodig hebt om aan lab 05 te beginnen
./check.sh 05      # controleer lab 05
./check.sh all     # controleer alle labs tot nu toe
```

`setup.sh` past de manifests uit [webshop/](webshop/) toe. Die map is de eindstand van de Webshop na deze avond.

## Opruimen na afloop

Zie [00-startopdracht-aks](00-startopdracht-aks/README.md#opruimen-na-afloop). Laat je cluster niet de hele week draaien: dat kost geld.
