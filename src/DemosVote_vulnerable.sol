// SPDX-License-Identifier: MIT 
pragma solidity 0.8.20; 
 
contract DemosVote { 
    // Structure d'un scrutin 
    struct Scrutin { 
        string question; 
        string[] options; 
        uint dateDebut; 
        uint dateFin; 
        bool estActif; 
        address createur; 
    } 
 
    // Structure d'un électeur 
    struct Electeur { 
        bool estInscrit; 
        bool aVote; 
        uint voteChoisi; 
    } 
 
    // Structure des résultats 
    struct Resultat { 
        uint nombreVotes; 
    } 
 
    // Propriétés du contrat 
    address public administrateur; 
    Scrutin public scrutin; 
    mapping(address => Electeur) public electeurs; 
    mapping(uint => Resultat) public resultats; 
    uint public totalVotes; 
 
    // Événements 
    event ScrutinCree(string question, uint dateDebut, uint dateFin); 
    event ElecteurInscrit(address compte); 
    event VoteExprime(address compte, uint indexOption); 
    event ResultatFinal(string gagnant, uint nombreVotes); 
 
    constructor() { 
        administrateur = msg.sender; 
    } 
 
    // ============================================== 
    //  CRÉATION ET GESTION DU SCRUTIN 
    // ============================================== 
 
    function creerScrutin( 
        string memory question, 
        string[] memory options, 
        uint dureeHeures 
    ) public { 
        scrutin.question = question; 
        scrutin.options = options; 
        scrutin.dateDebut = block.timestamp; 
        scrutin.dateFin = block.timestamp + dureeHeures * 1 hours; 
        scrutin.estActif = true; 
        scrutin.createur = msg.sender; 
         
        // Initialisation des résultats à zéro 
        for (uint i = 0; i < options.length; i++) { 
            resultats[i].nombreVotes = 0; 
        } 
         
        emit ScrutinCree(question, scrutin.dateDebut, scrutin.dateFin); 
    } 
 
    function cloturerScrutin() public { 
        scrutin.estActif = false; 
        // Recherche du gagnant 
        uint indexGagnant = 0; 
        uint maxVotes = 0; 
        for (uint i = 0; i < scrutin.options.length; i++) { 
            if (resultats[i].nombreVotes > maxVotes) { 
                maxVotes = resultats[i].nombreVotes; 
                indexGagnant = i; 
            } 
        } 
        emit ResultatFinal(scrutin.options[indexGagnant], maxVotes); 
    } 
 
    function prolongerVote(uint nouvellesHeures) public { 
        scrutin.dateFin = block.timestamp + nouvellesHeures * 1 hours; 
    } 
 
    // ============================================== 
    //  INSCRIPTION DES ÉLECTEURS 
    // ============================================== 
 
    function inscrireElecteur(address compte) public { 
        electeurs[compte].estInscrit = true; 
        electeurs[compte].aVote = false; 
        emit ElecteurInscrit(compte); 
    } 
 
    function desinscrireElecteur(address compte) public { 
        delete electeurs[compte]; 
    } 
 
    // ============================================== 
    //  DÉPOUILLEMENT DU VOTE 
    // ============================================== 
 
    function voter(uint indexOption) public { 
        // Vérifications 
        require(scrutin.estActif, "Le scrutin n'est pas actif"); 
        require(block.timestamp >= scrutin.dateDebut, "Vote pas encore ouvert"); 
        require(block.timestamp <= scrutin.dateFin, "Vote ferme"); 
        require(electeurs[msg.sender].estInscrit, "Non inscrit"); 
        require(!electeurs[msg.sender].aVote, "A deja vote"); 
        require(indexOption < scrutin.options.length, "Option invalide"); 
 
        // Enregistrement du vote 
        electeurs[msg.sender].aVote = true; 
        electeurs[msg.sender].voteChoisi = indexOption; 
         
        // Comptage 
        resultats[indexOption].nombreVotes += 1; 
        totalVotes += 1; 
         
        emit VoteExprime(msg.sender, indexOption); 
    } 
 
    // ============================================== 
    //  CONSULTATION DES RÉSULTATS 
    // ============================================== 
 
    function obtenirResultat(uint indexOption) public view returns (uint) { 
        return resultats[indexOption].nombreVotes; 
    } 
 
    function obtenirQuestion() public view returns (string memory) { 
        return scrutin.question; 
    } 
 
    function obtenirOptions() public view returns (string[] memory) { 
        return scrutin.options; 
    } 
 
    // ============================================== 
    //  FONCTIONS ADMINISTRATEUR 
    // ============================================== 
 
    function modifierAdministrateur(address nouveauAdmin) public { 
        administrateur = nouveauAdmin; 
    } 
 
    function annulerScrutin() public { 
        scrutin.estActif = false; 
    } 
} 