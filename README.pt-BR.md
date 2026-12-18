# BatteryBar

**Monitor nativo de bateria para macOS em estilo Ilha Dinâmica e Barra de Menus para periféricos sem fio 2.4 GHz e Bluetooth.**

[Read in English](README.md)

O **BatteryBar** exibe a porcentagem de bateria em tempo real de mouses, teclados e periféricos sem fio diretamente ao redor da câmera do seu MacBook como uma **Ilha Dinâmica** interativa (com fallback automático em pílula flutuante para monitores externos) e também na **Barra de Menus** no estilo nativo da Apple — tudo em **Swift** puro (`SwiftUI` + `AppKit` + `IOKit`), sem dependências externas.

---

## Capturas de Tela

<p align="center">
  <img src="docs/screenshots/dynamic-island-expanded.svg" alt="Ilha Dinâmica do BatteryBar Expandida" width="760" />
</p>

<p align="center">
  <img src="docs/screenshots/dynamic-island-compact.svg" alt="Modo Compacto e Pulso Live Activity" width="760" />
</p>

<table>
  <tr>
    <td align="center" width="48%">
      <img src="docs/screenshots/menubar-popover.svg" alt="Popover na Barra de Menus" width="420" /><br />
      <sub><strong>Barra de Menus e Popover estilo Central de Controle</strong></sub>
    </td>
    <td align="center" width="52%">
      <img src="docs/screenshots/settings.svg" alt="Ajustes Nativos do macOS" width="380" /><br />
      <sub><strong>Ajustes Nativos do macOS</strong></sub>
    </td>
  </tr>
</table>

---

## Recursos

- **Ilha Dinâmica integrada à câmera (Notch)**
  - Visual preto OLED contínuo com curvas côncavas (`NotchShape`) encaixadas perfeitamente na moldura superior da tela do MacBook.
  - **Modo compacto:** mostra até dois dispositivos lado a lado nas asas esquerda e direita da câmera, ou ícone + porcentagem monoespaçada + mini anel circular colorido.
  - **Modo expandido (passar o mouse ou clicar):** abre com animação *spring* exibindo cartões translúcidos com anéis circulares animados, ícone de carregamento, selo de conexão (`2.4 GHz` / `Bluetooth`), tensão da bateria (`mV` / `V` quando disponível) e última atualização.
  - **Pulsos estilo Live Activity:** a ilha se alarga brevemente nas laterais da câmera quando o periférico começa a carregar, entra em bateria baixa ou é conectado.
  - **Suporte a múltiplos monitores:** fixa-se automaticamente na tela com notch ou vira uma pílula flutuante no topo de monitores externos.
- **Barra de Menus e Popover padrão macOS**
  - Ícone vetorial de bateria estilo Apple (`isTemplate` automático para modo claro/escuro) + porcentagem.
  - Popover translúcido estilo Central de Controle e janela de Ajustes nativa do macOS.
- **Integração com o sistema**
  - Notificações de bateria baixa via `UNUserNotificationCenter` com histerese.
  - Iniciar automaticamente com o macOS (`SMAppService`).
  - Atualização automática ao acordar do repouso e renomeação personalizada de dispositivos.
  - Diagnóstico via linha de comando (`--probe`).

---

## Dispositivos e Protocolos Suportados

| Driver | Conexão | Periféricos / Chipsets | Observações |
| --- | --- | --- | --- |
| `CompxDriver` | 2.4 GHz / USB | **Redragon** (`3554:F5D5`, `3554:F55D`, `3554:F55E`), **VXE / ATK**, **LAMZU**, **Kysona**, **AJAZZ**, **Attack Shark** e receptores CompX `0xFF02:0x0002` | Lê `%`, estado de carregamento e tensão (`mV`) via report HID `0x08` |
| `Report08Driver` | 2.4 GHz | **Redragon Invader Pro** (`25A7:FA7E`), **Fantech Helios Go XD5**, **Endgame Gear XM2we**, **DAREU A950** | Feature report `0x08` (17 bytes) |
| `NativeBluetoothDriver` | Bluetooth / BLE | Qualquer periférico Bluetooth ou BLE (ex.: **Redragon Kumara Pro `BT5.0 KB`**, linha Magic da Apple, Keychron, etc.) | Combina IORegistry `BatteryPercent` com `pmset -g accps` para serviço BLE `0x180F` |
| `StandardHIDBatteryDriver` | 2.4 GHz / USB | Dispositivos com usos padrão HID `Battery Strength` (`0x06:0x20`) ou `RemainingCapacity` (`0x85:0x66`) | Leitura direta via `IOHIDElement` |
| `KnownReceiverDriver` | 2.4 GHz | Receptores sem telemetria de bateria (`25A7:FA70`, `3554:FA09`) | Exibe orientação para usar modo Bluetooth caso o teclado suporte |

> **Sobre o receptor `25A7:FA70` (ex.: Redragon Kumara Pro / Fizz Pro):** o firmware desse dongle 2.4 GHz não envia dados de bateria pela porta USB. Se o seu teclado for tri-mode, conecte-o via **Bluetooth (`BT5.0 KB`)** para ver a bateria dele automaticamente junto com o mouse no 2.4 GHz.

---

## Requisitos

- **macOS 14.0+** (Apple Silicon `arm64`)
- **Xcode Command Line Tools** (`xcode-select --install`) — não precisa instalar o Xcode completo.

---

## Compilação e Instalação

```zsh
git clone https://github.com/serpa18/BatteryBar.git
cd BatteryBar

# Compila, gera o AppIcon.icns, assina (ad-hoc) e instala em /Applications/BatteryBar.app
zsh scripts/build.sh
```

Para apenas compilar em `build/BatteryBar.app` sem copiar para `/Applications`:

```zsh
zsh scripts/build.sh --no-install
```

Para abrir o app:

```zsh
open /Applications/BatteryBar.app
```

---

## Diagnóstico de Hardware (`--probe`)

Use a flag `--probe` para listar os dispositivos HID detectados, status da permissão e leituras brutas:

```zsh
/Applications/BatteryBar.app/Contents/MacOS/BatteryBar --probe
```

---

## Permissão de Monitoramento de Entrada (macOS)

Para ler relatórios HID proprietários de receptores USB 2.4 GHz, o macOS exige a permissão **Monitoramento de Entrada** em **Ajustes do Sistema > Privacidade e Segurança > Monitoramento de Entrada**.

- Clique em **Permitir acesso** / **Liberar** dentro do BatteryBar para abrir a tela de privacidade.
- **Sobre recompilações ad-hoc:** ao recompilar localmente sem certificado persistente, o *hash* do binário muda. Se o macOS continuar bloqueando após uma atualização, remova (`-`) a entrada antiga e adicione (`+`) o `/Applications/BatteryBar.app` novamente, ou execute:

```zsh
tccutil reset ListenEvent com.gabrielserpa.BatteryBar
```

---

## Licença

Distribuído sob a [Licença MIT](LICENSE).
