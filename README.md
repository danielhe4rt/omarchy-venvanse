# Doses TDAH pro Omarchy

Um plugin de barra pro [Omarchy](https://omarchy.org) que faz duas perguntas: **qual remédio eu tomo** e **já tomei hoje?**

Você escolhe a medicação num menu dentro do painel (Venvanse, Concerta, Ritalina ou Ritalina LA), marca a dose num clique e a barra conta o efeito restante com a duração daquele remédio. O painel mostra a curva de efeito, em que horário você REALMENTE costuma tomar e, para os de ação curta, quantas doses já foram no dia. E quando você marca, rola uma comemoração em tela cheia, porque tomar o remédio em dia merece festa.

> Fork de [danielhe4rt/omarchy-venvanse](https://github.com/danielhe4rt/omarchy-venvanse), feito para quem usa outras medicações para TDAH além do Venvanse. O crédito do plugin original é todo do Daniel.

![A comemoração ao marcar a dose](docs/comemoracao.gif)

---

## Escolhendo a medicação

O menu fica logo abaixo do título do painel, em **Medicação**. Ele mostra o perfil ativo e grava a escolha no mesmo arquivo de dados das doses (`doses.json`), então a escolha sobrevive a reinícios e atualiza o plugin em todos os monitores.

| Medicação | Princípio ativo | Efeito estimado | Janela padrão | Doses por dia |
|---|---|---|---|---|
| Venvanse | Lisdexanfetamina | 10 h | 08:00–13:00 | 1 |
| Concerta | Metilfenidato OROS | 12 h | 07:00–11:00 | 1 |
| Ritalina | Metilfenidato | 4 h | 07:00–16:00 | até 3 |
| Ritalina LA | Metilfenidato LA | 8 h | 08:00–12:00 | 1 |

Cada dose guarda a medicação usada. Se você trocar de remédio no meio do dia, a dose antiga continua com a duração e o histórico dela, e a próxima dose já entra com o perfil novo. O painel passa a contar as doses da medicação escolhida e mantém as outras na lista de doses do dia, então dá para registrar a nova mesmo já tendo tomado a anterior. As estatísticas de horário são calculadas só com as doses da medicação selecionada; sequência e adesão continuam valendo para o dia, não importa o remédio.

As durações e janelas são **estimativas iniciais**, não valores clínicos. Dá para ajustar sem tocar no código (veja [Configuração](#configuração)).

### Várias doses no dia

Para medicações de ação curta, como a Ritalina, o botão **Tomei agora** continua disponível depois da primeira dose e mostra qual dose vem a seguir (`2ª dose`, `3ª dose`). O painel lista todas as doses de hoje com o horário em que cada efeito acaba e um `×` para remover uma dose específica, não só a última. Quando o número usual do perfil é atingido, o plugin avisa e deixa **Registrar dose extra** para o caso de o dia ter sido mais longo que o normal.

![Ritalina com duas doses no dia](docs/painel-ritalina.png)

---

## Como funciona

Se liga na barra: ela fica ali do lado do relógio, com o tempo de efeito que ainda resta e uma barrinha que vai esvaziando.

![O plugin na barra do Omarchy](docs/barra.png)

O dia tem três momentos:

- **Antes da janela**: a cápsula fica apagada, sem te encher o saco.
- **Janela aberta**: chega um lembrete. Na última hora ela fica vermelha e vem a "última chamada".
- **Depois da dose:** contagem regressiva na barra e um aviso quando o efeito acaba.

Clique esquerdo abre o painel. Clique direito marca a primeira dose do dia direto, sem abrir nada.

| Hora de tomar | Já tomou |
|---|---|
| ![Painel antes da dose](docs/painel-pendente.png) | ![Painel com a curva de efeito](docs/painel-tomado.png) |

No painel você encontra:

- o **menu de medicação** com os quatro perfis;
- a **curva de efeito** da última dose, com um marcador de agora e a fase (subindo, pico, estável, descendo);
- a lista de doses do dia quando há mais de uma;
- botões pra corrigir o horário da última dose (−15 e +15 min, "esqueci de marcar há 30 min") e desfazer;
- o **horário mais provável** da primeira dose daquela medicação, em que as doses recentes pesam mais, então rotina nova ganha rápido;
- a faixa dos **últimos 30 dias**, com dose fora da janela em vermelho;
- sequência, adesão, porcentagem dentro da janela e total de doses.

---

## Ficou doente? Justifica o dia

Tem dia que você não toma, e tá tudo bem. Ficar doente não pode zerar a sua sequência, né?

Em "Hoje não vou tomar" você escolhe `Doente`, `Pausa` ou `Sem remédio`, e os lembretes do dia param. Esqueceu de avisar? Clica no dia na faixa dos últimos 30 dias e justifica depois.

| Dia passado | Hoje |
|---|---|
| ![Justificando um dia passado](docs/painel-justificar.png) | ![Hoje justificado](docs/painel-doente.png) |

Um dia justificado **não quebra a sequência, mas também não soma**, e sai da conta da adesão. Se você acabar tomando no fim das contas, a dose vale e a justificativa some.

---

## Instalação

```bash
omarchy plugin add https://github.com/dekolira/omarchy-venvanse.git --enable
```

O Omarchy clona o repo em `~/.config/omarchy/plugins/he4rt.venvanse` e pergunta em que parte da barra colocar. Pra atualizar depois:

```bash
omarchy plugin update he4rt.venvanse
```

Se a mudança não aparecer depois de atualizar, roda `omarchy restart shell`. O shell guarda alguns arquivos do plugin em cache.

---

## Configuração

Fica na entrada do plugin no `~/.config/omarchy/shell.json`. As chaves abaixo continuam valendo:

| Chave | Padrão | O que faz |
|---|---|---|
| `dayStartHour` | `4` | Hora em que o dia vira. Dose às 01:30 conta pro dia anterior |
| `remind` | `true` | Lembra quando a janela abre e 1 hora antes de fechar |
| `notifyEffectEnd` | `true` | Avisa quando o efeito acaba |
| `celebration` | `true` | Comemoração em tela cheia ao marcar a dose |
| `sound` | `true` | Som na comemoração |
| `showCountdown` | `true` | Mostra o tempo restante na barra |

A duração e a janela vêm do perfil da medicação escolhida. Se você quiser um ajuste fino, estas chaves opcionais sobrescrevem o perfil inteiro:

| Chave | Exemplo | O que faz |
|---|---|---|
| `durationHours` | `12` | Força a duração do efeito, em horas, para todas as doses |
| `windowStart` | `"07:30"` | Força o início da janela da dose |
| `windowEnd` | `"11:30"` | Força o fim da janela da dose |

Essas três chaves são globais: valem para a medicação ativa e continuam valendo quando você troca de perfil. Se você configurou alguma delas na versão antiga e quer que a duração/janela do menu volte a mandar, apague a chave do `shell.json`. Janelas que cruzam a meia-noite (por exemplo, `22:00`–`02:00`) também são aceitas.

Para editar os perfis de verdade (duração e janela por medicação), o lugar é a lista `MEDICATIONS` no começo de `Doses.js`.

---

## Pelo terminal

Tudo também funciona por comando, bom pra amarrar num atalho:

```bash
omarchy-shell he4rt.venvanse take                    # marca a dose agora
omarchy-shell he4rt.venvanse takeAt 09:30            # marca num horário de hoje
omarchy-shell he4rt.venvanse undo                    # desfaz a última dose de hoje da medicação selecionada
omarchy-shell he4rt.venvanse medication              # mostra a medicação ativa
omarchy-shell he4rt.venvanse setMedication concerta  # troca a medicação
omarchy-shell he4rt.venvanse excuse sick             # justifica hoje
omarchy-shell he4rt.venvanse excuseDay 2026-11-01 "gripe"
omarchy-shell he4rt.venvanse unexcuse 2026-11-01
omarchy-shell he4rt.venvanse toggle                  # abre ou fecha o painel
omarchy-shell he4rt.venvanse status                  # texto com o estado atual
omarchy-shell he4rt.venvanse celebrate               # só a animação, não grava dose
```

As medicações aceitas em `setMedication` são `venvanse`, `concerta`, `ritalina` e `ritalina-la`. Os motivos prontos são `sick`, `pause` e `out`. Qualquer outro texto aparece do jeito que você escreveu.

---

## Seus dados

Fica TUDO num arquivo só, na sua máquina: `~/.local/state/he4rt-venvanse/doses.json`. O plugin não acessa a internet.

O arquivo guarda a medicação ativa e, em cada dose, a medicação que foi usada. Arquivos antigos, só com `at`, continuam funcionando: as doses antigas são lidas como Venvanse, que era o único perfil da versão anterior.

---

## Mas Daniel, essa curva é científica?

**NÃO.** Anota isso.

A curva é um desenho aproximado (uma curva de Bateman ajustada pra terminar na duração do perfil), não uma medição do seu corpo. O efeito de verdade muda de pessoa pra pessoa, e o "pico" do painel é só uma estimativa. As durações de cada medicação são valores iniciais para o gráfico, não recomendação de dose.

Esse plugin é um **lembrete com gráficos**, não orientação médica. A janela de horário, a dose, a quantidade de doses e qualquer pausa são conversa pra ter com quem te acompanha, não com a sua barra de status.

---

## Desenvolvendo

```bash
tests/run.sh      # testa a lógica (node) e o painel fora da tela (qmltestrunner)
docs/render.sh    # gera de novo as imagens de docs/
```

A lógica fica toda em `Doses.js`, sem depender de QML, então dá pra testar com node puro. O catálogo de medicações e os textos de cada perfil ficam no começo desse arquivo.

As imagens do painel e a animação são geradas do QML real do plugin, com **dados fictícios** e peças simuladas no lugar dos componentes do shell. Então no seu desktop os botões e bordas podem mudar um pouco, e as cores seguem o seu tema.

---

Beba água, tome o remédio e **da comunidade para a comunidade.**

Licença [MIT](LICENSE).
