// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

/// @title DemosVoteSecurise : version corrigée de DemosVote (Étape 3)
/// @notice Mêmes fonctionnalités et mêmes signatures publiques que le contrat vulnérable,
///         afin de réutiliser DemosVote_Attaquant.sol sans modification (Étape 4).
/// @dev Principe : un contrat = un scrutin. Pour une nouvelle élection, on redéploie.
contract DemosVoteSecurise {
    // ==============================================
    //  TYPES ET CONSTANTES
    // ==============================================

    // [F4, F11] Machine à états explicite à la place du simple booléen estActif
    enum Etat {
        Aucun,    // aucun scrutin créé
        Ouvert,   // scrutin créé, vote possible dans la fenêtre [dateDebut, dateFin]
        Cloture,  // résultat final publié (irréversible)
        Annule    // annulé par l'administrateur (irréversible)
    }

    struct Scrutin {
        string question;
        string[] options;
        uint dateDebut;
        uint dateFin;
        address createur;
    }

    struct Electeur {
        bool estInscrit;
        bool aVote;
        uint voteChoisi; // [F12] jamais renseigné : conservé uniquement pour garder la même ABI
    }

    struct Resultat {
        uint nombreVotes;
    }

    // [F3] Bornes sur les paramètres (évite les scrutins absurdes et les boucles non bornées)
    uint public constant NB_OPTIONS_MIN = 2;
    uint public constant NB_OPTIONS_MAX = 20;
    uint public constant DUREE_MIN_HEURES = 1;
    uint public constant DUREE_MAX_HEURES = 720; // 30 jours
    uint public constant PROLONGATION_MAX_HEURES = 24;

    // ==============================================
    //  ÉTAT
    // ==============================================
    address public administrateur;
    Etat public etat;
    Scrutin public scrutin;
    bool public aEteProlonge;          // [F6] une seule prolongation possible
    bool public aUnGagnant;            // [F5]
    uint public indexGagnant;          // [F5]
    uint public nbInscrits;            // [F13] vérifiable : totalVotes <= nbInscrits
    uint public totalVotes;
    mapping(address => Electeur) public electeurs;
    mapping(uint => Resultat) public resultats;

    // ==============================================
    //  ÉVÉNEMENTS (transparence, [F13])
    // ==============================================
    event ScrutinCree(string question, uint dateDebut, uint dateFin);
    event ElecteurInscrit(address compte);
    event ElecteurDesinscrit(address compte);
    event VoteExprime(address indexed compte); // [F12] l'option choisie n'est plus publiée
    event ScrutinProlonge(uint ancienneFin, uint nouvelleFin);
    event ScrutinAnnule(address par);
    event ResultatFinal(string gagnant, uint nombreVotes);
    event AdministrateurModifie(address ancien, address nouveau);

    // ==============================================
    //  MODIFICATEUR
    // ==============================================
    // [F1, F6, F7, F9, F10, F11] Contrôle d'accès unique, réutilisé partout
    modifier onlyAdmin() {
        require(msg.sender == administrateur, "Reserve a l'administrateur");
        _;
    }

    constructor() {
        administrateur = msg.sender;
    }

    // ==============================================
    //  CRÉATION ET GESTION DU SCRUTIN
    // ==============================================

    /// [F1] onlyAdmin ; [F2] un seul scrutin par contrat ; [F3] validation des paramètres
    function creerScrutin(
        string memory question,
        string[] memory options,
        uint dureeHeures
    ) public onlyAdmin {
        require(etat == Etat.Aucun, "Un scrutin existe deja");
        require(bytes(question).length > 0, "Question vide");
        require(
            options.length >= NB_OPTIONS_MIN && options.length <= NB_OPTIONS_MAX,
            "Nombre d'options invalide"
        );
        require(
            dureeHeures >= DUREE_MIN_HEURES && dureeHeures <= DUREE_MAX_HEURES,
            "Duree invalide"
        );
        for (uint i = 0; i < options.length; i++) {
            require(bytes(options[i]).length > 0, "Option vide");
        }

        scrutin.question = question;
        scrutin.options = options;
        scrutin.dateDebut = block.timestamp;
        scrutin.dateFin = block.timestamp + dureeHeures * 1 hours;
        scrutin.createur = msg.sender;
        etat = Etat.Ouvert;
        // [F2] Pas de remise à zéro nécessaire : le scrutin est créé une seule fois,
        // resultats, totalVotes et aVote partent donc de leur valeur par défaut (0 / false).

        emit ScrutinCree(question, scrutin.dateDebut, scrutin.dateFin);
    }

    /// [F4] Clôture permise à tous, mais seulement APRÈS dateFin ; [F5] une seule fois,
    /// avec gestion explicite de l'égalité et de l'absence de vote.
    function cloturerScrutin() public {
        require(etat == Etat.Ouvert, "Scrutin non ouvert ou deja termine");
        require(block.timestamp > scrutin.dateFin, "Le scrutin n'est pas termine");
        etat = Etat.Cloture; // effet AVANT l'émission : impossible de rejouer

        uint maxVotes = 0;
        uint idx = 0;
        uint nbEx = 0; // nombre d'options ayant le maximum de voix (> 0)
        for (uint i = 0; i < scrutin.options.length; i++) {
            uint v = resultats[i].nombreVotes;
            if (v > maxVotes) {
                maxVotes = v;
                idx = i;
                nbEx = 1;
            } else if (v == maxVotes && v > 0) {
                nbEx++;
            }
        }

        if (maxVotes > 0 && nbEx == 1) {
            aUnGagnant = true;
            indexGagnant = idx;
            emit ResultatFinal(scrutin.options[idx], maxVotes);
        } else {
            emit ResultatFinal("Aucun gagnant (egalite ou aucun vote)", maxVotes);
        }
    }

    /// [F6] Administrateur seulement, avant la fin, une seule fois, 1 à 24 h,
    /// calculée à partir de la fin actuelle (on ne peut jamais raccourcir).
    function prolongerVote(uint nouvellesHeures) public onlyAdmin {
        require(etat == Etat.Ouvert, "Le scrutin n'est pas actif");
        require(block.timestamp <= scrutin.dateFin, "Vote ferme");
        require(!aEteProlonge, "Deja prolonge");
        require(
            nouvellesHeures >= 1 && nouvellesHeures <= PROLONGATION_MAX_HEURES,
            "Duree de prolongation invalide"
        );
        aEteProlonge = true;
        uint ancienne = scrutin.dateFin;
        scrutin.dateFin = ancienne + nouvellesHeures * 1 hours;
        emit ScrutinProlonge(ancienne, scrutin.dateFin);
    }

    // ==============================================
    //  INSCRIPTION DES ÉLECTEURS
    // ==============================================

    /// [F7] onlyAdmin, adresse non nulle, fenêtre limitée ;
    /// [F8] refuse une réinscription : aVote ne peut plus jamais repasser à false.
    function inscrireElecteur(address compte) public onlyAdmin {
        require(_inscriptionsOuvertes(), "Inscriptions closes");
        require(compte != address(0), "Adresse invalide");
        require(!electeurs[compte].estInscrit, "Deja inscrit");
        electeurs[compte].estInscrit = true;
        nbInscrits += 1;
        emit ElecteurInscrit(compte);
    }

    /// [F9] onlyAdmin ; interdit si l'électeur a déjà voté ; pas de `delete`
    function desinscrireElecteur(address compte) public onlyAdmin {
        require(_inscriptionsOuvertes(), "Inscriptions closes");
        require(electeurs[compte].estInscrit, "Non inscrit");
        require(!electeurs[compte].aVote, "A deja vote");
        electeurs[compte].estInscrit = false;
        nbInscrits -= 1;
        emit ElecteurDesinscrit(compte);
    }

    function _inscriptionsOuvertes() internal view returns (bool) {
        return etat == Etat.Aucun ||
            (etat == Etat.Ouvert && block.timestamp <= scrutin.dateFin);
    }

    // ==============================================
    //  DÉPOUILLEMENT DU VOTE
    // ==============================================
    function voter(uint indexOption) public {
        require(etat == Etat.Ouvert, "Le scrutin n'est pas actif");
        require(block.timestamp >= scrutin.dateDebut, "Vote pas encore ouvert");
        require(block.timestamp <= scrutin.dateFin, "Vote ferme"); // clôture automatique
        require(electeurs[msg.sender].estInscrit, "Non inscrit");
        require(!electeurs[msg.sender].aVote, "A deja vote");
        require(indexOption < scrutin.options.length, "Option invalide");

        // Effets (aucun appel externe : pas de risque de réentrance)
        electeurs[msg.sender].aVote = true;
        // [F12] on ne stocke PAS le choix de l'électeur
        resultats[indexOption].nombreVotes += 1;
        totalVotes += 1;

        emit VoteExprime(msg.sender);
    }

    // ==============================================
    //  CONSULTATION DES RÉSULTATS
    // ==============================================

    /// [F13] revert si l'index n'existe pas, au lieu de renvoyer 0
    function obtenirResultat(uint indexOption) public view returns (uint) {
        require(indexOption < scrutin.options.length, "Option invalide");
        return resultats[indexOption].nombreVotes;
    }

    function obtenirQuestion() public view returns (string memory) {
        return scrutin.question;
    }

    function obtenirOptions() public view returns (string[] memory) {
        return scrutin.options;
    }

    /// Vrai uniquement dans la fenêtre de vote (clôture automatique par le temps)
    function estActif() public view returns (bool) {
        return etat == Etat.Ouvert &&
            block.timestamp >= scrutin.dateDebut &&
            block.timestamp <= scrutin.dateFin;
    }

    // ==============================================
    //  FONCTIONS ADMINISTRATEUR
    // ==============================================

    /// [F10] onlyAdmin, adresse non nulle, événement
    function modifierAdministrateur(address nouveauAdmin) public onlyAdmin {
        require(nouveauAdmin != address(0), "Adresse invalide");
        require(nouveauAdmin != administrateur, "Deja administrateur");
        emit AdministrateurModifie(administrateur, nouveauAdmin);
        administrateur = nouveauAdmin;
    }

    /// [F11] onlyAdmin, seulement pendant le vote, irréversible, votes conservés, événement
    function annulerScrutin() public onlyAdmin {
        require(etat == Etat.Ouvert, "Le scrutin n'est pas actif");
        require(block.timestamp <= scrutin.dateFin, "Vote ferme");
        etat = Etat.Annule;
        emit ScrutinAnnule(msg.sender);
    }
}
