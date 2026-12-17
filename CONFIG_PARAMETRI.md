# KioskBrowser 1.7.4 - Riferimento operativo di config.json

Data: 17 dicembre 2026. Riferimento: Browser 1.7.4. Questo documento elenca le proprietà previste dal parser, comprese quelle disabilitate nell'esempio stand-alone. Un campo letto dal parser non implica che ogni suo effetto sia implementato: i limiti rilevati sono indicati sotto.

## Regole di compilazione

- Il file è `config.json`, accanto a KioskBrowser.exe. Usare UTF-8, nomi delle proprietà esattamente come riportati e punto come separatore decimale quando applicabile.
- Usare booleani JSON `true` e `false`, numeri senza virgolette, stringhe tra doppi apici, liste tra parentesi quadre e oggetti tra parentesi graffe. Il parser effettua alcune conversioni tolleranti, ma la guida non le usa come formato di configurazione.
- Non duplicare proprietà e non aggiungere campi inventati: una proprietà sconosciuta può essere ignorata senza rendere evidente l'errore.
- Un oggetto opzionale può essere assente o `null`; un valore di altro tipo per una sezione può portare al fallback. Un errore di caricamento può produrre una configurazione di emergenza: il semplice avvio non prova che tutti i valori siano stati applicati.
- I valori fuori intervallo vengono spesso corretti in memoria. Le tabelle distinguono default e intervalli effettivamente controllati; non trattare la correzione automatica come accettazione del valore inserito.
- I default riportati sono quelli del caricamento ordinario, non necessariamente quelli del modello di emergenza. La configurazione di esempio esplicita le scelte stand-alone ed evita i default storici specifici della distribuzione originale.
- I percorsi JSON Windows richiedono backslash raddoppiati. Esempio generico: `"C:\\cartella\\file"`; una UNC generica in JSON è `"\\\\server.example.invalid\\share"`.

## Parametri alla radice

| Proprietà            | Tipo e default ordinario           | Valori attesi ed effetto                                                                                                                                                                                            |
| -------------------- | ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `schemaVersion`      | stringa, `"2.0.0"`                 | Versione dello schema di configurazione, distinta dalla versione 1.7.4 del prodotto. Usare `"2.0.0"`.                                                                                                               |
| `configVersion`      | intero o null, `null`              | Versione ordinale per configurazione remota. Nell'esempio locale lasciare null; non usarla come numero di versione del Browser.                                                                                     |
| `publishedAt`        | stringa o null, `null`             | Metadato di pubblicazione, normalmente ISO 8601 UTC. Non è una data di scadenza. Lasciare null per configurazioni solo locali.                                                                                      |
| `publishedBy`        | stringa o null, `null`             | Metadato di pubblicazione. Non è un account o una credenziale di login. Lasciare null per configurazioni solo locali.                                                                                               |
| `startUrl`           | stringa, `"about:blank"`           | URI assoluto http, https, about o app. Per un sito usare HTTPS esplicito. Un indirizzo senza protocollo può essere corretto in http: non affidarsi a questo comportamento.                                          |
| `helpUrl`            | stringa o null, `null`             | Pagina della guida per il comando Help; usare URL HTTPS autorizzato. Assente/vuota: guida non configurata.                                                                                                          |
| `allowedDomains`     | lista di stringhe, `[]` nel parser | Host ammessi, con supporto ai pattern. Lista vuota: nessuna restrizione da questa lista. Includere anche i redirect necessari a SSO.                                                                                |
| `blockedDomains`     | lista di stringhe, `[]` nel parser | Host negati; il blocco prevale sull'ammissione. Usare host/pattern e non URL completi.                                                                                                                              |
| `enableDevTools`     | booleano, `false`                  | Abilita strumenti sviluppatore. Lasciare false per l'utilizzo ordinario.                                                                                                                                            |
| `allowDownloads`     | booleano, `false`                  | Consente download dal contenuto web. Lasciare false salvo esigenza concordata.                                                                                                                                      |
| `clearCacheOnStart`  | booleano, `true`                   | Richiede pulizia dei dati di navigazione all'avvio. Può richiedere nuova autenticazione; non disabilitarlo solo per mascherare un problema SSO.                                                                     |
| `retryAttempts`      | intero, `3`                        | Tentativi di navigazione: atteso >= 0. I negativi diventano 0; non risulta un limite superiore nel validatore.                                                                                                      |
| `retryDelay`         | intero in ms, `5000`               | Atteso 1000-60000. Sotto 1000 torna a 5000; sopra 60000 diventa 60000.                                                                                                                                              |
| `timeout`            | intero in ms, `30000`              | Timeout di caricamento, atteso 1000-300000. Sotto 1000 torna a 30000; sopra 300000 viene limitato a 300000.                                                                                                         |
| `maxMemoryMB`        | intero in MB, `1024`               | Atteso 0-4096; 0 indica nessun limite. Negativi diventano 0, sopra 4096 viene limitato. Non è la RAM da installare né un watchdog esterno.                                                                          |
| `enableLogging`      | booleano, `true`                   | Abilita logging applicativo su file. Non garantisce l'assenza di ogni messaggio di bootstrap quando false.                                                                                                          |
| `logLevel`           | stringa, `"Info"`                  | `Debug`, `Info`, `Warn`, `Error`, `Fatal`, con normalizzazione delle maiuscole. `Warning` non è il valore accettato: usare `Warn`. Valore invalido: Info.                                                           |
| `exitKey`            | stringa, `"Ctrl+Shift+Alt+X"`      | Combinazione di uscita. Formato verificato: modificatori `Ctrl`, `Shift`, `Alt`, separati da +, poi tasto alfanumerico. La regex non prova che qualunque nome di tasto funzioni: collaudare la combinazione scelta. |
| `enableSplashScreen` | booleano, `true`                   | Abilita schermata iniziale.                                                                                                                                                                                         |

Gli oggetti radice previsti sono `autoRefresh`, `authTimeout`, `proxySettings`, `logging`, `cyclicRotation`, `iconSettings`, `sideBar`, `navigationOverlay`, `webView`, `mqtt` e `autoUpdate`. Le rispettive proprietà sono elencate qui sotto.

## autoRefresh

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `autoRefresh.enabled` | booleano, false | Ricarica periodica della pagina. Esempio: false. |
| `autoRefresh.intervalMinutes` | intero, 5 | Minuti tra ricariche, >= 1. Se < 1 torna a 5. |
| `autoRefresh.onlyWhenIdle` | booleano, true | Ricarica soltanto durante inattività. |
| `autoRefresh.idleMinutes` | intero, 5 | Minuti d'inattività richiesti, >= 1. Se < 1 torna a 5. |

## authTimeout

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `authTimeout.enabled` | booleano, false | Monitoraggio degli stalli di autenticazione. Esempio: false finché non viene collaudato sul sito. |
| `authTimeout.stallSeconds` | intero, 60 | Atteso >= 10 secondi; valori inferiori tornano a 60. Non è un timeout della sessione Windows. |
| `authTimeout.action` | stringa, `"errorPage"` | `errorPage`, `fallbackUrl`, `restart`. Il validatore normalizza in minuscolo; valori diversi tornano al default. |
| `authTimeout.fallbackUrl` | stringa o null, null | URI assoluto richiesto per fallbackUrl. Se manca o non è valido, l'azione torna a errorPage. Usare HTTPS. |

## proxySettings

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `proxySettings.useSystemProxy` | booleano, true | Preferenza letta dal parser. Nel sorgente esaminato non è stata trovata un'applicazione di questo campo all'ambiente WebView2: non considerarlo un comando per abilitare o disabilitare il proxy Windows. |
| `proxySettings.proxyServer` | stringa, vuota | Server proxy legacy, senza credenziali. Non è stato trovato un collegamento operativo a WebView2: non usarlo per configurare il proxy di rete. |
| `proxySettings.proxyPort` | intero, 8080 | Atteso 1-65535; valori invalidi tornano a 8080. Stesso limite di effetto operativo del server. |
| `proxySettings.bypassList` | lista di stringhe | Il default compilato è una lista storica di host, da non ereditare in una nuova distribuzione; qui è `[]`. AuthenticationService la usa anche per riconoscere host intranet. Non equivale necessariamente alla lista di esclusione proxy di Windows. |

Nessun proxy dedicato è impostato dall'esempio. Verificare la rete e le impostazioni effettive di Windows con il collega IT. I campi legacy restano documentati perché previsti dal parser.

## logging

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `logging.maxLogFileSizeMB` | intero, 10 | Dimensione di rotazione prevista in MB, >= 1; valori inferiori tornano a 10. Non è un limite globale della cartella. |
| `logging.maxLogFiles` | intero, 5 | Numero previsto di file mantenuti per la politica di rotazione, >= 1; valori inferiori tornano a 5. Altri log diagnostici possono avere gestione distinta. |
| `logging.logPath` | stringa, `"logs"` | Percorso log relativo alla directory dell'applicazione o assoluto. Non tutti i percorsi diagnostici dipendono da questo parametro: la configurazione logging mantiene anche cartelle sotto la directory applicativa. |
| `logging.enableDiagnosticLogging` | booleano, false | Diagnostica aggiuntiva di bootstrap. Abilitare solo per indagine mirata e gestire i log come dati aziendali. |

## cyclicRotation

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `cyclicRotation.enabled` | booleano, false | Rotazione automatica delle pagine. Esempio: false. |
| `cyclicRotation.cyclicUrls` | lista di stringhe, `[]` | URL assoluti di destinazione. Servono almeno due destinazioni valide per la rotazione; collaudare accesso e autenticazione di ciascuna. |
| `cyclicRotation.cyclicIntervalSeconds` | intero, 10 | Atteso 5-3600 secondi. Sotto 5 torna a 10; sopra 3600 diventa 3600. |

Se rotazione e refresh globale sono entrambi attivi e sono presenti almeno due URL di rotazione, il validatore dà precedenza alla rotazione e disattiva autoRefresh globale. Non attivare entrambi sperando di sommare le due funzioni.

## iconSettings

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `iconSettings.basePath` | stringa, `"Resources/Icons"` | Directory delle icone. Mantenere il percorso relativo della consegna. |
| `iconSettings.fallbackIcon` | stringa, `"default.png"` | Icona sostitutiva quando manca quella richiesta. Dopo il fallback il programma può usare un segnaposto. |

## sideBar.theme

`sideBar` e `theme` possono essere assenti o null. I colori sono stringhe esadecimali HTML `#RRGGBB`; null/vuoto mantiene il tema. I valori qui riportati sono quelli dichiarati per il tema neutro; `useLegacyTheme=true` richiede il tema storico.

| Proprietà | Tipo/default del tema neutro | Utilizzo |
| --- | --- | --- |
| `sideBar.theme.backgroundColor` | stringa/null, `#EBEBEC` | Sfondo del pannello. |
| `sideBar.theme.borderColor` | stringa/null, `#E2E3E4` | Bordo del pannello. |
| `sideBar.theme.hoverColor` | stringa/null, `#E2E3E4` | Sfondo al passaggio del puntatore. |
| `sideBar.theme.selectedColor` | stringa/null, `#E71316` | Sfondo del pulsante selezionato. |
| `sideBar.theme.textColor` | stringa/null, `#222222` | Testo ordinario. |
| `sideBar.theme.textSelectedColor` | stringa/null, `#FFFFFF` | Testo selezionato. |
| `sideBar.theme.iconColor` | stringa/null, `#222222` | Icone ordinarie. |
| `sideBar.theme.iconSelectedColor` | stringa/null, `#FFFFFF` | Icone selezionate. |
| `sideBar.theme.footerIconColor` | stringa/null, `#54585A` | Icone dei comandi di utilità. |
| `sideBar.theme.useLegacyTheme` | booleano, false | Richiede il tema storico e prevale sulle personalizzazioni del tema neutro. |

## navigationOverlay e pulsanti

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `navigationOverlay.enabled` | booleano, true | Abilita pannello di navigazione. |
| `navigationOverlay.buttons` | lista di oggetti, `[]` | Pulsanti; ogni elemento usa le proprietà sotto. |
| `navigationOverlay.buttons[].icon` | stringa, vuota | Nome/percorso relativo dell'icona, es. `System/mdi-home.png`. |
| `navigationOverlay.buttons[].tooltip` | stringa, vuota | Testo visualizzato del pulsante. |
| `navigationOverlay.buttons[].action` | stringa, vuota | URL oppure comando interno ammesso. Un comando sconosciuto non diventa automaticamente una navigazione valida. |
| `navigationOverlay.buttons[].autoRefresh` | oggetto/null, null | Override del refresh per la pagina del pulsante; null eredita quello globale. |
| `navigationOverlay.buttons[].autoRefresh.enabled` | booleano, false nell'override | Abilitazione del refresh per la pagina. |
| `navigationOverlay.buttons[].autoRefresh.intervalMinutes` | intero, 5 | Atteso >= 1 minuto. Non è garantita la stessa correzione del validatore globale: usare valori già validi. |
| `navigationOverlay.buttons[].autoRefresh.onlyWhenIdle` | booleano, true | Attende inattività per quella pagina. |
| `navigationOverlay.buttons[].autoRefresh.idleMinutes` | intero, 5 | Atteso >= 1 minuto d'inattività. |
| `navigationOverlay.buttons[].virtualKeyboard` | booleano/null, null | Preferenza tastiera della pagina: true mostra, false nasconde, null usa il comportamento predefinito. Il servizio globale deve essere abilitato. |

Comandi gestiti dal coordinatore: `app://home` (dashboard interna), `app://restart` (riavvio applicativo), `app://info` (informazioni), `app://help` (guida), `app://exit` e `app://shutdown` (richieste di uscita), `overlay://status` (informazioni) e `overlay://validate` (verifica integrazione). `app://shutdown` non va presentato come comando di spegnimento del PC. Non aggiungere task o eseguibili come azioni JSON.

Esempio da adattare per un pulsante sito, senza credenziali nell'URL:

```json
{
  "icon": "default.png",
  "tooltip": "Portale",
  "action": "https://portal.example.invalid/",
  "autoRefresh": null,
  "virtualKeyboard": null
}
```

Il dominio `.invalid` è un esempio non operativo: va sostituito dall'IT con il sito approvato. Le icone System della consegna sono disponibili senza download aggiuntivi.

## webView - Policy di injection

Questi campi regolano l'injection JavaScript dell'applicazione. Non sono le liste dei siti visitabili e non configurano l'SSO.

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `webView.injectorAuthDomainBlacklist` | lista di stringhe, fallback incorporato | Assente o vuota usa la lista auth incorporata: login.microsoftonline.com, login.microsoft.com, login.windows.net, account.microsoft.com, login.microsoftonline-ppe.com. Una lista non vuota la sostituisce, non la estende. |
| `webView.injectorUseWhitelist` | booleano, false | true consente injection soltanto sugli host della whitelist. Non abilita la navigazione a quegli host. |
| `webView.injectorWhitelistAllowedHosts` | lista di stringhe, `[]` | Host/pattern di injection ammessi in modalità whitelist. Con modalità whitelist attiva e lista effettiva vuota, nessun host è ammesso. |

Mantenere i default durante il primo collaudo SSO. Una modifica alle liste può interferire con input, touch o pagine di autenticazione e deve essere verificata sul sito effettivo.

## webView.touch

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `webView.touch.allowScroll` | booleano, true | Scorrimento delle pagine. |
| `webView.touch.allowPinchZoom` | booleano, false | Zoom con gesto pinch. |
| `webView.touch.allowSwipeNavigation` | booleano, false | Gesto indietro/avanti del browser. |
| `webView.touch.suppressLongPressTooltip` | booleano, true | Soppressione tooltip da pressione prolungata. |
| `webView.touch.allowTextSelection` | booleano, false | Selezione del testo. |
| `webView.touch.allowContextMenu` | booleano, false | Menu contestuale. |

Gli effetti dipendono anche dalla pagina e dalla policy di injection: verificare su touch e su mouse reali.

## webView.virtualKeyboard

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `webView.virtualKeyboard.enabled` | booleano, false | Abilita servizio e pulsante flottante tastiera. Esempio: false. |
| `webView.virtualKeyboard.keyboardType` | stringa, `"osk"` | Tipi previsti: `osk` e `tabletpc`. Richiedono i rispettivi componenti Windows; non installano una tastiera. |
| `webView.virtualKeyboard.bubbleSize` | intero, 56 | Diametro del pulsante in pixel; usare positivo e collaudare con DPI/display. |
| `webView.virtualKeyboard.bubbleMarginRight` | intero, 16 | Margine destro in pixel, atteso >= 0. |
| `webView.virtualKeyboard.bubbleMarginBottom` | intero, 16 | Margine inferiore in pixel, atteso >= 0. |
| `webView.virtualKeyboard.keyboardTopMargin` | intero, 8 | Distanza rispetto alla tastiera, in pixel, atteso >= 0. |

Il parser legge i numeri, ma non è stata attestata una correzione generale per ogni geometria. Usare i default e verificare dimensionamento, apertura e chiusura sulla macchina. Questa funzione non scrive automaticamente impostazioni Windows.

## mqtt - Documentato, disabilitato nell'esempio

Se la sezione è assente o null, il client non viene avviato. Nell'esempio è presente con `enabled=false`. La configurazione MQTT non è necessaria per l'SSO e non viene attivata da questa guida.

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `mqtt.enabled` | booleano, false | Interruttore del client remoto. Deve restare false. |
| `mqtt.brokerHost` | stringa, vuota | Host del broker per un futuro incarico separato. |
| `mqtt.brokerPort` | intero, 8883 | Porta TLS prevista; operativamente 1-65535, da validare prima dell'uso. |
| `mqtt.clientId` | stringa, vuota | Identità client; se vuota il modello usa il nome macchina. Non è una password. |
| `mqtt.caCertPath` | stringa, vuota | Percorso CA; un relativo viene risolto rispetto alla directory applicativa. Materiale non incluso. |
| `mqtt.clientCertPath` | stringa, vuota | Percorso certificato client, stessa risoluzione. Materiale non incluso. |
| `mqtt.clientKeyPath` | stringa, vuota | Percorso del materiale privato, mai contenuto della chiave. Materiale non incluso. |
| `mqtt.certThumbprint` | stringa, vuota | Se valorizzato seleziona il certificato nel Windows Store invece dei file PEM client. |
| `mqtt.certStoreName` | stringa, `"My"` | Nome store Windows compatibile, normalmente My. |
| `mqtt.certStoreLocation` | stringa, `"LocalMachine"` | Store Windows: LocalMachine o CurrentUser, con permessi coerenti all'identità del processo. |
| `mqtt.reconnectDelaySeconds` | intero, 5 | Base del ritardo di riconnessione; usare un intero positivo. Non tutti gli intervalli sensati sono imposti dal parser. |

## autoUpdate - Documentato, disabilitato nell'esempio

Se assente o null il servizio non è configurato; con oggetto e `enabled=false` è esplicitamente spento. La consegna usa la seconda forma. Non rimuovere soltanto il flag lasciando l'intenzione implicita.

| Proprietà | Tipo/default | Valori attesi ed effetto |
| --- | --- | --- |
| `autoUpdate.enabled` | booleano, false | Deve restare false in questa distribuzione. Gli aggiornamenti sono manuali con applicazione chiusa. |
| `autoUpdate.shareRoot` | stringa, default aziendale compilato | UNC della sorgente update. Il default compilato appartiene a un altro contesto e non va usato. L'esempio lo sostituisce con una UNC non operativa sotto standalone.invalid, con funzione spenta. |
| `autoUpdate.checkIntervalMinutes` | intero, 60 | Atteso >= 1; valori inferiori tornano a 60. Inattivo quando enabled=false. |
| `autoUpdate.countdown` | intero, 10 | Secondi del conto alla rovescia, >= 1; valori inferiori tornano a 10. |
| `autoUpdate.snoozeMinutes` | intero, 30 | Minuti di rinvio, >= 1; valori inferiori tornano a 30. |
| `autoUpdate.maxSnooze` | intero, 3 | Numero massimo di rinvii, >= 0; negativi tornano a 3. |

Questa sezione non configura Windows Update o gli aggiornamenti di WebView2. L'abilitazione del vecchio percorso applicativo, che richiede altri componenti di deploy, è fuori dal pacchetto e non va usata come prova stand-alone.

## Parametri non presenti e limiti

Le impostazioni di rete/proxy Windows e i requisiti di autenticazione del sito restano esterni. Usare le modifiche previste in [DEPLOY_MANUALE_IT.md](DEPLOY_MANUALE_IT.md), verificare la configurazione effettiva e non usare l'avvio con fallback come prova di configurazione corretta.
