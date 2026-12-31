# Diario Bimbi – iOS 1.1

Progetto nativo SwiftUI (iOS 17+), senza SDK esterni. Pronto per la compilazione di preflight su macOS con Xcode. Il bundle ID proposto è `com.gmigazzi.diariobimbi`: selezionare il team Apple Developer e confermare la disponibilità prima di archiviare e distribuire.

## Funzioni

- Calendario mensile, riepilogo evacuazioni, registrazione con un tocco delle icone.
- Profili indipendenti, icone preferite e dettagli facoltativi. Bristol disattivata all'inizio; nessun valore predefinito.
- Eventi aggiuntivi: tentativo fallito, perdite, mal di pancia, aria, farmaci, acqua, alimentazione, febbre, vomito, pipì, sonno, nota.
- Statistiche descrittive per periodo e report PDF con note opzionali.
- Notifica giornaliera opzionale, generica; nessuna valutazione clinica.
- JSON locale, scrittura atomica, protezione del file con iOS Data Protection, esclusione dei dati dal backup automatico, schermata offuscata quando l'app è inattiva. Nessun account aggiuntivo; nessun traffico di rete per i profili non condivisi.
- Backup manuale JSON e importazione non distruttiva, con anteprima, deduplicazione e conflitti non sovrascritti.

## Migrazione dal DiarioCacca web originale (da completare solo dopo la verifica della build iOS)

1. Non disinstallare la PWA e non cancellare i dati di Safari.
2. Una volta pubblicata su **lo stesso identico indirizzo** la modifica web inclusa in questo ramo, aprire la PWA originale sul dispositivo che contiene lo storico. Se non appare il pulsante di esportazione, chiuderla e riaprirla dopo il collegamento a Internet.
3. Toccare “Esporta storico per Diario Bimbi” e salvare il file JSON in File, in un luogo privato.
4. Nell'app nativa creare il profilo corretto e selezionarlo. In Impostazioni > Importa diario / backup scegliere il file. Verificare l'anteprima e confermare. Ogni data conserva il conteggio e la nota originali; nessun orario o tipo Bristol viene inventato.
5. Confrontare i totali mese per mese. Conservare il file di backup e la vecchia app fino a quando tutto è stato verificato.
6. Gli eventi web aggregati non vanno confusi con eventi individuali. L'importazione dello stesso file sullo stesso profilo non duplica i dati; una diversa versione dello stesso giorno risulta in conflitto, senza sostituire la registrazione già importata.
7. I backup nativi si uniscono per ID. Per il diario condiviso, importare lo storico su un solo iPhone e invitare l’altro: creando due profili indipendenti i loro ID saranno diversi, anche se hanno lo stesso nome. Non vengono uniti automaticamente.

## Condivisione familiare 1.1 (da verificare su dispositivi reali)

- Impostazioni > Condivisione familiare > Condividi questo profilo. L’attivazione richiede conferma esplicita: tutto lo storico di quel profilo (incluse note e dettagli di salute) sarà salvato su iCloud.
- Invitare i familiari attraverso la schermata Apple, con accesso privato alle sole persone invitate. L’altro iPhone apre l’invito; in alternativa incolla il link in “Unisciti tramite invito”. Occorrono Apple Account distinti con iCloud attivo.
- Gli altri profili, impostazioni, promemoria e metadati di coordinamento non vengono condivisi. Il nome facoltativo di chi registra viene aggiunto alle nuove registrazioni, visibile ai partecipanti.
- Aggiornamento automatico a intervalli di circa 15 secondi mentre l’app è attiva, dipendente dalla rete; pulsante “Sincronizza adesso”. Nessuna promessa di notifiche push o sincronizzazione ad app chiusa.
- La copia locale è salvata prima di qualsiasi sincronizzazione; il confronto a tre versioni combina aggiunte, modifiche e cancellazioni indipendenti. In caso di conflitto, nessuna sovrascrittura automatica: risolvere esplicitamente e conservare prima un backup.
- I permessi si gestiscono tramite Apple. Revocare un invito non cancella le copie locali, esportazioni o screenshot già ottenuti. Il limite corrente del singolo profilo condiviso è 20 MB.
- Evitare profili reali prima di verificare su due iPhone: adesione invito a caldo e a freddo, invio in entrambe le direzioni, modalità aereo e riconnessione, aggiunte simultanee, modifica/cancellazione in conflitto, revoca, cambio Apple Account, riavvio app e importazione backup 1.0. Verificare che un secondo profilo non condiviso resti esclusivamente locale.

### Configurazione Apple prima della distribuzione

1. [Apple Developer – Identifiers](https://developer.apple.com/account/resources/identifiers/list): creare il contenitore iCloud `iCloud.com.gmigazzi.diariobimbi`; abilitare iCloud con CloudKit sul bundle ID `com.gmigazzi.diariobimbi`, associando solo quel contenitore. Rigenerare i profili di provisioning.
2. [CloudKit Console](https://icloud.developer.apple.com/): sull’ambiente Development predisporre il tipo di record `FamilyDiaryV1` con campo `payload` di tipo Asset. Distribuire lo schema nell’ambiente Production per TestFlight. Non aggiungere dati reali alla console; nessuna tabella pubblica per i dati del diario. L’app usa database Private e Shared.
3. Controllare che la build firmata contenga l’entitlement CloudKit per il contenitore e l’ambiente Production. La sola preflight unsigned non prova la firma né il servizio iCloud.
4. Dopo upload su TestFlight aggiungere la build al gruppo privato, provare con dati fittizi, e solo dopo importare lo storico effettivo.

## Build
- `swift test --package-path ios` verifica il modello.
- Aprire `ios/DiarioBimbi.xcodeproj` in Xcode, selezionare il target DiarioBimbi e il team Apple Developer.
- Il workflow iOS Preflight verifica test e compilazione unsigned per il simulatore.
- Per TestFlight: registrare il bundle ID su Apple Developer, creare la scheda app in App Store Connect, configurare il signing e il profilo di distribuzione, archiviare e caricare dal sistema di build macOS autorizzato. Il ramo non carica automaticamente una build e non contiene segreti.

## Limiti
La condivisione iCloud è implementata ma non certificata finché non si completa il collaudo con due dispositivi; non sono previsti widget, Face ID o sincronizzazione in background. Non importare dati reali finché il percorso di migrazione non è stato provato su iPhone con dati fittizi. Nessun dato di bambini, backup o screenshot reali deve essere committato in GitHub.

