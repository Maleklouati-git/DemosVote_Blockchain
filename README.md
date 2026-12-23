# DemosVote : audit et sécurisation

Projet Sécurité Blockchain et Contrats Intelligents.

## Structure
- `src/DemosVote_vulnerable.sol` : contrat fourni (vulnérable, ne jamais déployer en production)
- `src/DemosVote_Attaquant.sol` : contrat d'attaque (Étape 2), une fonction par faille F1 à F13
- `src/DemosVote_Securise.sol` : version corrigée (Étape 3)
- `test/DemosVote_Vulnerable.t.sol` : 18 tests, chaque attaque réussit sur le contrat vulnérable
- `test/DemosVote_Securise.t.sol` : 24 tests, chaque attaque est bloquée sur le contrat sécurisé
- `docs/` : rapport LaTeX, présentation, captures (`docs/images/`)

## Installation et exécution
```bash
curl -L https://foundry.paradigm.xyz | bash && foundryup
forge install foundry-rs/forge-std
forge test -vv                                       # les 42 tests
forge test --match-test test_F8_ -vvvv               # un test avec trace
forge coverage --match-contract DemosVoteSecuriseTest
```
