// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/Test.sol";
import "../src/DemosVote_Securise.sol";
import "../src/DemosVote_Attaquant.sol";

/// Étape 4 : le MÊME contrat d'attaque est rejoué contre la version sécurisée.
/// Ici un test PASSE quand l'attaque est BLOQUÉE (revert attendu avec le bon message).
contract DemosVoteSecuriseTest is Test {
    DemosVoteSecurise cible;
    DemosVoteAttaquant att;

    address admin = makeAddr("admin");
    address attaquant = makeAddr("attaquant");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address carol = makeAddr("carol");

    string constant ERR_ADMIN = "Reserve a l'administrateur";
    string constant AUCUN = "Aucun gagnant (egalite ou aucun vote)";

    event ResultatFinal(string gagnant, uint nombreVotes);
    event ElecteurDesinscrit(address compte);
    event ScrutinProlonge(uint ancienneFin, uint nouvelleFin);
    event ScrutinAnnule(address par);
    event AdministrateurModifie(address ancien, address nouveau);
    event ElecteurInscrit(address compte);
    event ScrutinCree(string question, uint dateDebut, uint dateFin);

    function _options() internal pure returns (string[] memory o) {
        o = new string[](3);
        o[0] = "Pour";
        o[1] = "Contre";
        o[2] = "Abstention";
    }

    function setUp() public {
        vm.prank(admin);
        cible = new DemosVoteSecurise();
        vm.prank(attaquant);
        att = new DemosVoteAttaquant(address(cible));

        vm.startPrank(admin);
        cible.creerScrutin("Adopter le budget ?", _options(), 24);
        cible.inscrireElecteur(alice);
        cible.inscrireElecteur(bob);
        cible.inscrireElecteur(carol);
        vm.stopPrank();
    }

    // =====================================================
    //  PARTIE A : les attaques F1 à F13 sont bloquées
    // =====================================================

    function test_F1_creation_refusee_au_tiers_et_unique() public {
        string[] memory o = new string[](2);
        o[0] = "Pirate";
        o[1] = "Autre";
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF1_ecraserScrutin("Detourne", o, 1);
        assertEq(cible.obtenirQuestion(), "Adopter le budget ?");

        // même l'administrateur ne peut pas écraser le scrutin existant
        vm.prank(admin);
        vm.expectRevert("Un scrutin existe deja");
        cible.creerScrutin("Autre", o, 1);
    }

    function test_F2_etat_coherent_apres_tentative_decrasement() public {
        vm.prank(alice);
        cible.voter(2);
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF2_etatIncoherent();
        assertEq(cible.totalVotes(), 1);
        assertEq(cible.obtenirResultat(2), 1);
        assertEq(cible.obtenirOptions().length, 3);
    }

    function test_F3_attaques_bloquees_et_validation_des_parametres() public {
        vm.startPrank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF3a_dureeNulle();
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF3b_sansOption();
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF3c_nOptions(500);
        vm.stopPrank();

        // validations côté administrateur (contrat neuf)
        vm.startPrank(admin);
        DemosVoteSecurise neuf = new DemosVoteSecurise();
        string[] memory deux = new string[](2);
        deux[0] = "Oui";
        deux[1] = "Non";
        vm.expectRevert("Duree invalide");
        neuf.creerScrutin("Q", deux, 0);
        vm.expectRevert("Duree invalide");
        neuf.creerScrutin("Q", deux, 721);
        vm.expectRevert("Nombre d'options invalide");
        neuf.creerScrutin("Q", new string[](0), 24);
        vm.expectRevert("Nombre d'options invalide");
        neuf.creerScrutin("Q", new string[](21), 24);
        vm.expectRevert("Question vide");
        neuf.creerScrutin("", deux, 24);
        deux[1] = "";
        vm.expectRevert("Option vide");
        neuf.creerScrutin("Q", deux, 24);
        vm.stopPrank();
    }

    function test_F4_cloture_prematuree_impossible() public {
        vm.prank(attaquant);
        vm.expectRevert("Le scrutin n'est pas termine");
        att.attaqueF4_cloturerTropTot();
        // même appelée directement par n'importe qui, avant la fin
        vm.expectRevert("Le scrutin n'est pas termine");
        cible.cloturerScrutin();
        // le vote reste possible
        vm.prank(alice);
        cible.voter(0);
        assertEq(cible.obtenirResultat(0), 1);
    }

    function test_F5_resultat_final_correct_et_non_rejouable() public {
        // cas 1 : un gagnant
        vm.prank(alice);
        cible.voter(0);
        vm.prank(bob);
        cible.voter(0);
        vm.prank(carol);
        cible.voter(1);
        vm.warp(block.timestamp + 25 hours);
        vm.expectEmit(false, false, false, true);
        emit ResultatFinal("Pour", 2);
        cible.cloturerScrutin();
        assertTrue(cible.aUnGagnant());
        assertEq(cible.indexGagnant(), 0);
        // rejeu impossible
        vm.expectRevert("Scrutin non ouvert ou deja termine");
        cible.cloturerScrutin();
    }

    function test_F5_zero_vote_et_egalite_signales() public {
        // zéro vote
        vm.warp(block.timestamp + 25 hours);
        vm.expectEmit(false, false, false, true);
        emit ResultatFinal(AUCUN, 0);
        cible.cloturerScrutin();
        assertFalse(cible.aUnGagnant());
    }

    function test_F5_egalite_signalee() public {
        vm.prank(alice);
        cible.voter(0);
        vm.prank(bob);
        cible.voter(1);
        vm.warp(block.timestamp + 25 hours);
        vm.expectEmit(false, false, false, true);
        emit ResultatFinal(AUCUN, 1);
        cible.cloturerScrutin();
        assertFalse(cible.aUnGagnant());
    }

    function test_F6_prolongation_encadree() public {
        // un tiers ne peut pas prolonger
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF6_prolonger(2);
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF6_prolonger(0); // ni raccourcir

        (, , uint finAvant, ) = cible.scrutin();

        // durée invalide
        vm.startPrank(admin);
        vm.expectRevert("Duree de prolongation invalide");
        cible.prolongerVote(0);
        vm.expectRevert("Duree de prolongation invalide");
        cible.prolongerVote(25);

        // prolongation légitime, une seule fois
        vm.expectEmit(false, false, false, true);
        emit ScrutinProlonge(finAvant, finAvant + 2 hours);
        cible.prolongerVote(2);
        vm.expectRevert("Deja prolonge");
        cible.prolongerVote(1);
        vm.stopPrank();
        (, , uint finApres, ) = cible.scrutin();
        assertEq(finApres, finAvant + 2 hours);
    }

    function test_F6_prolongation_impossible_apres_expiration() public {
        vm.warp(block.timestamp + 25 hours);
        vm.prank(admin);
        vm.expectRevert("Vote ferme");
        cible.prolongerVote(2);
        vm.prank(alice);
        vm.expectRevert("Vote ferme");
        cible.voter(0);
    }

    function test_F7_electeurs_fantomes_impossibles() public {
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF7_creerFantomes(5);
        assertEq(cible.nbInscrits(), 3);

        vm.startPrank(admin);
        vm.expectRevert("Adresse invalide");
        cible.inscrireElecteur(address(0));
        vm.stopPrank();

        vm.warp(block.timestamp + 25 hours);
        vm.prank(admin);
        vm.expectRevert("Inscriptions closes");
        cible.inscrireElecteur(makeAddr("tardif"));
    }

    function test_F8_double_vote_impossible() public {
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF8_doubleVote(0, 4);

        vm.prank(alice);
        cible.voter(0);
        // réinscription refusée, même par l'administrateur
        vm.prank(admin);
        vm.expectRevert("Deja inscrit");
        cible.inscrireElecteur(alice);
        // second vote refusé
        vm.prank(alice);
        vm.expectRevert("A deja vote");
        cible.voter(0);
        assertEq(cible.obtenirResultat(0), 1);
        assertEq(cible.totalVotes(), 1);
    }

    function test_F9_desinscription_protegee() public {
        vm.prank(bob);
        cible.voter(1);

        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF9_desinscrire(bob);
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF9_desinscrire(carol);

        // l'administrateur lui-même ne peut pas effacer un électeur ayant voté
        vm.prank(admin);
        vm.expectRevert("A deja vote");
        cible.desinscrireElecteur(bob);
        (bool inscrit, bool aVote, ) = cible.electeurs(bob);
        assertTrue(inscrit);
        assertTrue(aVote);
        assertEq(cible.obtenirResultat(1), 1);

        // fonctionnalité légitime : désinscrire quelqu'un qui n'a pas voté
        vm.expectEmit(false, false, false, true);
        emit ElecteurDesinscrit(carol);
        vm.prank(admin);
        cible.desinscrireElecteur(carol);
        assertEq(cible.nbInscrits(), 2);
        vm.prank(carol);
        vm.expectRevert("Non inscrit");
        cible.voter(0);
    }

    function test_F10_prise_de_controle_admin_impossible() public {
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF10_prendreAdmin();
        assertEq(cible.administrateur(), admin);

        vm.startPrank(admin);
        vm.expectRevert("Adresse invalide");
        cible.modifierAdministrateur(address(0));
        vm.expectRevert("Deja administrateur");
        cible.modifierAdministrateur(admin);

        address nouveau = makeAddr("nouveau");
        vm.expectEmit(false, false, false, true);
        emit AdministrateurModifie(admin, nouveau);
        cible.modifierAdministrateur(nouveau);
        vm.stopPrank();
        assertEq(cible.administrateur(), nouveau);
        // l'ancien administrateur a perdu ses droits
        vm.prank(admin);
        vm.expectRevert(bytes(ERR_ADMIN));
        cible.annulerScrutin();
    }

    function test_F11_annulation_protegee_et_tracee() public {
        vm.prank(attaquant);
        vm.expectRevert(bytes(ERR_ADMIN));
        att.attaqueF11_annuler();
        assertTrue(cible.estActif());

        vm.prank(alice);
        cible.voter(0);
        vm.expectEmit(false, false, false, true);
        emit ScrutinAnnule(admin);
        vm.prank(admin);
        cible.annulerScrutin();

        // votes conservés, plus aucun vote accepté
        assertEq(cible.obtenirResultat(0), 1);
        vm.prank(bob);
        vm.expectRevert("Le scrutin n'est pas actif");
        cible.voter(0);
        // irréversible
        vm.prank(admin);
        vm.expectRevert("Le scrutin n'est pas actif");
        cible.annulerScrutin();
    }

    function test_F11_annulation_impossible_apres_la_fin() public {
        vm.warp(block.timestamp + 25 hours);
        vm.prank(admin);
        vm.expectRevert("Vote ferme");
        cible.annulerScrutin();
    }

    function test_F12_choix_de_lelecteur_non_publie() public {
        vm.recordLogs();
        vm.prank(alice);
        cible.voter(2);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1);
        assertEq(logs[0].topics.length, 2); // signature + compte (indexé)
        assertEq(logs[0].data.length, 0);   // aucune option dans l'événement

        (, , uint choix) = cible.electeurs(alice);
        assertEq(choix, 0);
        assertEq(att.attaqueF12_espionner(alice), 0);
    }

    function test_F13_evenements_et_controle_dindex() public {
        vm.expectRevert("Option invalide");
        cible.obtenirResultat(99);

        vm.recordLogs();
        vm.startPrank(admin);
        cible.prolongerVote(2);
        cible.desinscrireElecteur(carol);
        cible.annulerScrutin();
        vm.stopPrank();
        assertEq(vm.getRecordedLogs().length, 3); // une trace par action sensible
    }

    // =====================================================
    //  PARTIE B : propriétés exigées par le sujet
    // =====================================================

    function test_unElecteurNeVoteQuUneFois() public {
        vm.prank(alice);
        cible.voter(1);
        vm.prank(alice);
        vm.expectRevert("A deja vote");
        cible.voter(1);
        vm.prank(alice);
        vm.expectRevert("A deja vote");
        cible.voter(0);
        assertEq(cible.totalVotes(), 1);
    }

    function test_nonInscrit_ne_peut_pas_voter() public {
        vm.prank(attaquant);
        vm.expectRevert("Non inscrit");
        cible.voter(0);
    }

    function test_option_invalide_refusee() public {
        vm.prank(alice);
        vm.expectRevert("Option invalide");
        cible.voter(3);
    }

    function test_leScrutinSeFermeALaDatePrevue() public {
        (, , uint fin, ) = cible.scrutin();
        // à l'instant exact de la fin : encore valide
        vm.warp(fin);
        assertTrue(cible.estActif());
        vm.prank(alice);
        cible.voter(0);
        // une seconde après : fermé, sans aucune action de quiconque
        vm.warp(fin + 1);
        assertFalse(cible.estActif());
        vm.prank(bob);
        vm.expectRevert("Vote ferme");
        cible.voter(0);
        assertEq(cible.totalVotes(), 1);
    }

    function test_lesResultatsNePeuventPasEtreAlteres() public {
        vm.prank(alice);
        cible.voter(0);
        vm.prank(bob);
        cible.voter(0);
        vm.prank(carol);
        cible.voter(1);

        // toutes les attaques sont rejouées : aucune ne doit réussir
        bytes[12] memory attaques;
        string[] memory o = new string[](2);
        o[0] = "A";
        o[1] = "B";
        attaques[0] = abi.encodeCall(att.attaqueF1_ecraserScrutin, ("X", o, 1));
        attaques[1] = abi.encodeCall(att.attaqueF2_etatIncoherent, ());
        attaques[2] = abi.encodeCall(att.attaqueF3a_dureeNulle, ());
        attaques[3] = abi.encodeCall(att.attaqueF3b_sansOption, ());
        attaques[4] = abi.encodeCall(att.attaqueF4_cloturerTropTot, ());
        attaques[5] = abi.encodeCall(att.attaqueF6_prolonger, (100));
        attaques[6] = abi.encodeCall(att.attaqueF7_creerFantomes, (3));
        attaques[7] = abi.encodeCall(att.attaqueF8_doubleVote, (0, 5));
        attaques[8] = abi.encodeCall(att.attaqueF9_desinscrire, (alice));
        attaques[9] = abi.encodeCall(att.attaqueF10_prendreAdmin, ());
        attaques[10] = abi.encodeCall(att.attaqueF11_annuler, ());
        attaques[11] = abi.encodeCall(att.attaqueF3c_nOptions, (50));
        for (uint i = 0; i < attaques.length; i++) {
            vm.prank(attaquant);
            (bool ok, ) = address(att).call(attaques[i]);
            assertFalse(ok, "une attaque a reussi");
        }

        assertEq(cible.obtenirResultat(0), 2);
        assertEq(cible.obtenirResultat(1), 1);
        assertEq(cible.obtenirResultat(2), 0);
        assertEq(cible.totalVotes(), 3);
        assertEq(cible.administrateur(), admin);
        assertEq(cible.obtenirOptions().length, 3);
        assertEq(uint(cible.etat()), uint(DemosVoteSecurise.Etat.Ouvert));
    }

    function test_parcours_legitime_complet() public {
        vm.recordLogs();
        vm.prank(alice);
        cible.voter(0);
        vm.prank(bob);
        cible.voter(0);
        vm.prank(carol);
        cible.voter(2);
        assertEq(cible.obtenirResultat(0), 2);
        assertEq(cible.obtenirResultat(2), 1);
        assertEq(cible.totalVotes(), 3);
        assertLe(cible.totalVotes(), cible.nbInscrits());

        vm.warp(block.timestamp + 25 hours);
        vm.expectEmit(false, false, false, true);
        emit ResultatFinal("Pour", 2);
        cible.cloturerScrutin();
        assertEq(uint(cible.etat()), uint(DemosVoteSecurise.Etat.Cloture));
    }

    /// Cohérence : la somme des résultats vaut toujours totalVotes, quels que soient les choix
    function testFuzz_totalVotes_egal_somme_des_resultats(uint8 c1, uint8 c2, uint8 c3) public {
        vm.prank(alice);
        cible.voter(c1 % 3);
        vm.prank(bob);
        cible.voter(c2 % 3);
        vm.prank(carol);
        cible.voter(c3 % 3);
        uint somme = cible.obtenirResultat(0) + cible.obtenirResultat(1) + cible.obtenirResultat(2);
        assertEq(somme, cible.totalVotes());
        assertEq(somme, 3);
    }
}
