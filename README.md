# DemosVote : audit et sécurisation

Projet Sécurité Blockchain et Contrats Intelligents.

## Structure
- `src/DemosVote_vulnerable.sol` : contrat fourni (vulnérable, ne jamais déployer en production)
- `src/DemosVote_Attaquant.sol` : contrat d'attaque (Étape 2), une fonction par faille F1 à F13
- `test/DemosVote_Vulnerable.t.sol` : 18 tests Foundry prouvant les attaques (Étape 2)
- `src/DemosVote_Securise.sol` : version corrigée (Étape 3, à venir)
- `docs/` : rapport, présentation, captures Remix

## Installation et exécution
```bash
curl -L https://foundry.paradigm.xyz | bash && foundryup
forge install foundry-rs/forge-std
forge test -vv
```
