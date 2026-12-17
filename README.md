# KioskBrowser Suite

Uno spazio di lavoro Windows dedicato ad applicazioni web, dashboard e contenuti operativi, con navigazione controllata e un'interfaccia a schermo intero utilizzabile con mouse, tastiera e touch.

Questo è il repository pubblico di distribuzione di KioskBrowser Suite. Contiene pacchetti rilasciati, configurazione di esempio e documentazione per l'installazione e l'uso. Il codice sorgente non è distribuito in questo repository.

**[Apri la pagina della release KioskBrowser 1.7.4](https://github.com/kiosk-software-suite/kiosk-suite-distribution/releases/tag/v1.7.4)** per scaricare il pacchetto stand-alone Windows x64 e consultarne le note.

## A cosa serve

KioskBrowser offre un punto di accesso dedicato alle risorse web assegnate a una postazione: una dashboard, un portale operativo o più applicazioni selezionabili tramite pulsanti. La configurazione permette di definire contenuti, navigazione, aggiornamento delle pagine e modalità d'interazione senza ricompilare l'applicazione.

Può funzionare con configurazione locale oppure integrarsi con i componenti di gestione centralizzata della suite. L'accesso ai siti e l'autenticazione dipendono sempre dai servizi web e di identità utilizzati.

## Componenti e disponibilità

| Componente | Funzione | Stato rispetto a questa distribuzione |
| --- | --- | --- |
| KioskBrowser 1.7.4 | Client Windows a schermo intero basato su Windows Forms e WebView2 | Incluso nel pacchetto stand-alone |
| Configurazione locale e guide | Personalizzazione della postazione e istruzioni di deploy manuale | Incluse; documentazione in italiano |
| KioskConfigPublisher 1.0.1 | Gestione centralizzata delle configurazioni tramite MQTT, con storico e ispezione | Componente separato, non incluso nel pacchetto |
| Strumenti di deploy e manutenzione | Preparazione e distribuzione controllata degli ambienti gestiti | Separati; nessuno script incluso nel pacchetto stand-alone |
| Browser 2.0 WPF | Evoluzione dell'interfaccia e migrazione delle funzionalità | In sviluppo; non incluso |
| Supervisor Windows | Supervisione del processo e orchestrazione esterna degli aggiornamenti | Progetto futuro separato; non incluso |

## Funzionalità di KioskBrowser 1.7.4

### Spazio di lavoro e navigazione

- Finestra a schermo intero, senza bordi e mantenuta in primo piano.
- Pagina iniziale configurabile e pannello di navigazione con pulsanti, icone e descrizioni personalizzabili.
- Pagina Home interna, informazioni sull'applicazione e accesso alla guida quando configurata.
- Liste di domini ammessi e bloccati, con precedenza dei blocchi e gestione dei redirect da verificare per ciascuna applicazione.
- Controlli dedicati per download e strumenti sviluppatore, disabilitati nell'esempio distribuito.
- Tema del pannello personalizzabile tramite colori e icone.
- Schermata iniziale opzionale e combinazione di uscita configurabile.

### Aggiornamento dei contenuti e gestione della sessione

- Ricarica periodica globale o specifica per pagina, con possibilità di attendere l'inattività dell'utente.
- Rotazione automatica tra più URL con intervallo configurabile. Quando valida e attiva, prevale sulla ricarica periodica globale.
- Tentativi di navigazione, attese e timeout configurabili.
- Rilevamento opzionale degli stalli di autenticazione, con pagina di errore, URL alternativo o riavvio applicativo secondo configurazione.
- Gestione della cache e dei dati di navigazione, da impostare tenendo conto dell'autenticazione richiesta dai siti.
- Monitoraggio della memoria e diagnostica applicativa. Questi controlli operano mentre il processo è in esecuzione e non sostituiscono un supervisore esterno.

### Touch, tastiera e autenticazione

- Scorrimento, selezione del testo e soppressione dei tooltip da pressione prolungata configurabili per il contenuto web.
- Blocco di pinch zoom, navigazione tramite swipe e scorciatoie di zoom nel profilo applicativo della 1.7.4; i campi JSON corrispondenti non rendono tutte queste restrizioni liberamente modificabili.
- Controllo del menu contestuale e del trascinamento nel contenuto web.
- Tastiera virtuale Windows opzionale, richiamabile da un pulsante flottante con dimensione e posizione configurabili.
- Preferenza della tastiera per singola pagina e supporto CTRL temporaneo sulle pagine compatibili.
- Integrazione con l'autenticazione Windows e l'account principale del sistema tramite WebView2, soggetta alle policy aziendali e al comportamento del sito.
- Esclusioni e lista di host consentiti per gli interventi applicativi sul contenuto delle pagine di autenticazione.

La sessione WebView2 è distinta da quella del browser Edge abituale: l'accesso già effettuato in Edge non prova che il Single Sign-On funzioni nella postazione kiosk. La verifica va eseguita con l'account Windows e gli URL effettivi della postazione.

### Configurazione e diagnostica

- File `config.json` locale per contenuti, aspetto, navigazione, interazione e diagnostica.
- Log applicativi con livelli configurabili, rotazione e diagnostica aggiuntiva opzionale.
- Informazioni di stato e versione disponibili nell'applicazione.
- Supporto opzionale alla ricezione di configurazioni centralizzate tramite MQTT e ai relativi messaggi di stato.

La [guida completa a config.json](CONFIG_PARAMETRI.md) elenca proprietà, tipi, valori attesi, default e limiti effettivi. Alcuni campi legacy, come quelli del proxy, sono letti dal parser senza costituire una configurazione operativa di WebView2. Le modifiche di configurazione possono richiedere il riavvio dell'applicazione.

## Due modalità di utilizzo

| Aspetto | Stand-alone | Gestione centralizzata |
| --- | --- | --- |
| Configurazione | File locale gestito dal collega IT | Pubblicazione tramite Publisher e broker MQTT |
| Accesso alle applicazioni | Collegamento diretto ai siti e ai servizi di identità | Collegamento diretto ai siti e ai servizi di identità |
| Broker e Publisher | Non necessari | Necessari per il canale di configurazione centralizzato |
| Aggiornamento del software | Sostituzione manuale dell'applicazione chiusa | Canale distinto dalla configurazione, da predisporre e qualificare separatamente |
| Profilo del pacchetto pubblico 1.7.4 | MQTT e AutoUpdate disattivati | Non predisposto dalla consegna stand-alone |

Nel profilo centralizzato il client avvia le connessioni verso i servizi. Il percorso web, quello della configurazione e quello degli eventuali pacchetti software restano distinti: HTTPS per le applicazioni, MQTT su TLS per la messaggistica e, ove previsto, una share per manifest firmato e ZIP. Le porte normalmente attese sono rispettivamente 443, 8883 e 445; indirizzi, porte, certificati e autorizzazioni vanno definiti per l'ambiente di destinazione.

Il Publisher offre pubblicazione e ispezione delle configurazioni e uno storico. Ripubblicare una configurazione precedente come nuova versione non equivale al ritorno a una precedente versione del binario Browser. La conferma di ricezione o persistenza di una configurazione non dimostra da sola che il contenuto atteso sia effettivamente visibile.

## Pacchetto stand-alone 1.7.4

La [pagina della release](https://github.com/kiosk-software-suite/kiosk-suite-distribution/releases/tag/v1.7.4) contiene `KioskBrowser-Portable-1.7.4-standalone.zip` con:

- `Browser/KioskBrowser.exe`, applicazione Windows x64 con runtime .NET 10 incluso.
- `Browser/config.json`, configurazione neutra con pagina iniziale `about:blank`, MQTT e AutoUpdate disattivati.
- `Browser/Resources/Icons/`, icone utilizzate dall'interfaccia.
- `DEPLOY_MANUALE_IT.md`, istruzioni di installazione manuale e verifica del primo PC.
- `CONFIG_PARAMETRI.md`, riferimento completo dei parametri di configurazione.

Non sono inclusi script di deploy, recovery, sentinel, RecoveryGuard, task pianificati o servizi Windows. Il vecchio meccanismo di recovery è deprecato e non va reinstallato. L'esempio non contiene credenziali o impostazioni operative di una specifica sede.

## Prerequisiti e avvio

1. Utilizzare un PC Windows 10 o Windows 11 x64, nel rispetto delle policy IT e del ciclo di supporto del sistema operativo adottato.
2. Verificare che sia installato [Microsoft Edge WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). Se manca, il collega IT può installare la distribuzione Evergreen x64 dalla pagina ufficiale, con le autorizzazioni previste dall'organizzazione.
3. Estrarre il pacchetto in una cartella locale dedicata, mantenendo struttura e risorse. L'account utilizzatore deve poter creare i dati applicativi, i log e il profilo WebView2 richiesti dalla guida.
4. A Browser chiuso, personalizzare `Browser/config.json`: impostare `startUrl`, pulsanti, eventuale guida e regole di navigazione, includendo i domini necessari ai redirect di autenticazione. Lasciare `mqtt.enabled` e `autoUpdate.enabled` a `false` per questa modalità.
5. Avviare manualmente `Browser/KioskBrowser.exe` e completare le verifiche sotto prima di replicare la consegna.

**Non serve installare separatamente .NET 10:** il runtime è incluso. WebView2 Runtime resta un prerequisito esterno; la sola presenza del browser Edge non va usata come verifica della sua disponibilità.

Per la procedura completa consultare [Deploy manuale IT](DEPLOY_MANUALE_IT.md). Il [file di configurazione di esempio](config.example.json) è un modello da adattare e salvare come `Browser/config.json`; i valori ammessi e gli effetti di ciascuna proprietà sono descritti in [Parametri di configurazione](CONFIG_PARAMETRI.md).

### Verifiche essenziali sul primo PC

- Avvio riuscito e contenuto degli URL configurati correttamente visualizzato.
- SSO con l'account Windows previsto, identità effettiva corretta e redirect di autenticazione consentiti.
- Navigazione, pulsanti, touch e tastiera virtuale funzionanti secondo l'uso concordato.
- Chiusura e riapertura riuscite, con comportamento della sessione e della cache coerente con le esigenze del sito.
- MQTT e AutoUpdate mantenuti spenti e nessuna dipendenza da broker, Publisher o share per il funzionamento locale.

L'applicazione può avviarsi senza broker, ma le pagine remote richiedono rete, DNS, accesso ai servizi web e, quando previsto, servizi di identità funzionanti. Stand-alone descrive la gestione locale dell'applicazione, non garantisce il funzionamento offline dei siti.

## Confini con Windows e manutenzione

Durante il normale funzionamento il Browser applica i controlli dell'interfaccia e della tastiera nel processo, usa WebView2 e scrive i propri dati e log. Non configura criteri persistenti di lockdown, account, servizi o task pianificati. Le eventuali modifiche a Windows, come accesso automatico e shell dedicata, sono attività separate dell'operatore e non fanno parte di questo pacchetto.

La modalità a schermo intero e i controlli di navigazione non costituiscono un confine di sicurezza del sistema operativo. Privilegi dell'account, protezione del desktop, gestione delle credenziali e policy Windows restano responsabilità dell'ambiente IT.

Con AutoUpdate spento, gli aggiornamenti sono manuali: chiudere il Browser, conservare pacchetto e configurazione precedenti e sostituire i file solo secondo la procedura concordata. Non sostituire l'eseguibile mentre è in uso. Il profilo stand-alone non offre un riavvio automatico dopo la chiusura del processo né garantisce l'aggiornamento autonomo del binario.

Prima di un utilizzo continuativo verificare anche perdita della rete, errori di caricamento, riavvio del PC e ritorno al contenuto utilizzabile. Per gli ambienti centralizzati servono inoltre verifiche delle autorizzazioni per singola postazione, gestione del ciclo di vita dei certificati e separazione dei canali di configurazione e aggiornamento. La disponibilità delle funzioni non equivale alla qualificazione di ogni ambiente o a una certificazione di conformità.

Non inserire credenziali nel JSON. Profili WebView2, cookie e log possono contenere dati della sessione e non devono essere copiati da una postazione all'altra o pubblicati nelle segnalazioni.

## Tecnologia e direzione del prodotto

Browser 1.7.4 utilizza C#, .NET 10, Windows Forms e Microsoft Edge WebView2. La suite utilizza inoltre MQTTnet per la messaggistica, NLog per il logging e Json.NET per la gestione JSON. Il Publisher è un'applicazione a riga di comando separata.

La direzione successiva prevede Browser 2.0 su WPF/XAML, con WebView2 e componenti .NET condivisi. La migrazione richiede completamento della parità funzionale, integrazione con il Publisher e verifiche dedicate prima dell'adozione.

Il futuro Supervisor Windows è un progetto distinto per controllo della salute del processo, riavvii limitati e orchestrazione degli aggiornamenti da un processo esterno. È una direzione progettuale e non una funzione disponibile nel pacchetto 1.7.4.
