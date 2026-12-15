# 🦉 Coruja

Um amiguinho de mesa que mantém o computador acordado.

- **Olhos abertos**: a tela não descansa e o sistema não fica ocioso.
- **Olhos fechados**: o computador volta ao comportamento normal (descansa e hiberna).

Ela é pequena, fica num cantinho da tela e tem vida própria: respira, pisca, olha para o
mouse, passeia, toma café, almoça e dorme no ninho.

> Também existe para [Windows](https://github.com/RafaelRJesus/Windows_Coruja) e [Linux](https://github.com/RafaelRJesus/Linux_Coruja).

## Como usar

| Ação | O que acontece |
|---|---|
| Clicar nos **olhos** | Acorda / põe a coruja para dormir |
| Clicar na **orelha direita** (a do brinco) | Quando dormir: temporizador ou horário |
| Clicar na **orelha esquerda** | Animações: liga/desliga, opções e tamanho |
| Clicar na **barriga** | Carinho (olhinhos ^^ e corações) |
| Clicar **entre as orelhas** | Cafuné: ela fecha os olhos e inclina a cabeça |
| Passar o mouse **indo e voltando** na barriga | Cócegas: ela se contorce rindo |
| Clicar **5 vezes seguidas** nela | Fica tonta, com olhos em espiral e estrelinhas |
| Arrastar a coruja | Move pela tela (ela bate as asas) |
| Botão direito | Menu com tudo isso e "Sair" |

### Quando dormir (orelha direita)

Opcional. Escolha uma:

- **Sem limite**: fica acordada até você fechar os olhos dela.
- **Temporizador**: contagem regressiva (horas + minutos) e depois dorme sozinha.
- **Horário**: dorme num horário fixo. Se já passou hoje, vale para amanhã.

A pedra do brinco mostra a opção ativa: **laranja** = sem limite, **azul** = temporizador,
**verde** = horário. Passe o mouse sobre a coruja para ver quanto tempo falta.

### Animações (orelha esquerda)

**Sempre que acontece algo:**
- Acordar: o sol nasce atrás dela e ela se espreguiça.
- Dormir: o sol se põe, os olhos vão fechando e ela se aninha no ninho (com Zzz).
- Ser arrastada: bate as asas.
- Carinho na barriga: olhinhos felizes e corações.

**Aleatórias** (sorteadas, em intervalos variados, sem repetir a anterior):
olhar em volta, piar com notinhas, bater asas, pulinho, descansar no ninho,
bocejar (mais comum à noite) e passear pela tela.

**Chamar atenção** (opcional): de vez em quando faz carinha de filhote, com olhos grandes,
brilhantes e corações.

**Por horário** (opcional, uma vez por dia, num momento sorteado dentro da janela):

| Janela | Animação |
|---|---|
| 08:30 – 10:00 | Cafezinho (caneca com vapor) |
| 12:00 – 13:30 | Almoço (tigela de sementes) |
| 15:30 – 16:30 | Lanche (biscoito) |
| Sexta, 17:00 – 18:00 | Sextou! (chapéu de festa e confete) |
| 18:30 | Anoitecer: o sol baixa e os olhos ficam um pouco mais baixos |
| 06:00 | Amanhecer: o sol nasce e ela se espreguiça |

Também dá para ver qualquer animação na hora pelo menu "Ver uma animação agora…".

### Reações a você (orelha esquerda)

![Susto, cafuné, cócegas, tontura, cochilo, você voltou e o lembrete de água](docs/reacoes.png)

Ela percebe o que você faz e reage. Cada uma pode ser desligada no painel:

- **Susto**: o mouse passa muito rápido bem perto e ela arregala os olhos, arrepia as penas e solta um "!".
- **Cafuné**, **cócegas** e **tontura**: veja a tabela acima.
- **Você saiu**: depois de 10 minutos sem mexer no computador, ela cochila sentada. Quando você volta,
  acorda assustada e comemora.
- **Lembrete de água**: a cada 30, 45, 60 ou 90 minutos de atividade, ela segura um copinho e pede
  atenção. Clique nela e ela bebe junto; se ignorar, pergunta de novo em 15 minutos.

A tecla que ela aperta para manter o computador acordado não conta como atividade sua, então ela
percebe quando você saiu de verdade.

### Companheira de trabalho (orelha esquerda)

![Foco com faixa, levanta!, alongando, comemorando e os presentes: laço, cachecol, óculos e coroa](docs/companheira.png)

- **Levantar e alongar**: a cada 50 minutos de atividade (ou 30, 45, 60), ela pula com setinhas para
  cima pedindo que você se levante e depois faz um alongamento exagerado para você imitar. Clique nela
  para dizer "fiz!". Se você sair por 5 minutos ou mais, a contagem zera.
- **Foco (pomodoro)**: "Começar foco (25 min)" no painel ou no menu. Ela põe uma faixa na testa e fica
  quietinha, sem animações sorteadas, passeios ou lembretes. No fim, comemora e descansa 5 minutos
  no ninho. A dica do mouse mostra quanto falta.
- **Humor do dia**: a cada dia ela acorda **animada**, **preguiçosa** ou **curiosa**, e isso muda o
  ritmo e o tipo das animações. O humor aparece no painel.
- **Amizade e presentes**: cafuné, carinho, cócegas, beber água junto, recebê-la de volta e terminar
  um foco somam pontos. Com 10, 30, 60 e 100 pontos ela ganha **laço**, **cachecol**, **óculos** e
  **coroa**, comemora e já veste. No painel você escolhe qual ela usa.

### Leve

- Parada, a coruja usa de 8 a 12 quadros por segundo; 30 só durante uma animação.
- Quando está escondida (atrás de janelas, em outra mesa ou com a tela apagada), pausa tudo.
- Com as animações desligadas, fica parada e não usa processamento.
- Tamanhos: pequena (padrão), média e grande.

## Instalação

### macOS

Precisa das Ferramentas de Linha de Comando da Apple (o script oferece a instalação se faltar).

```bash
bash macos/instalar.sh
```

O script compila, gera o ícone e instala a Coruja em Aplicativos.
Na primeira vez que a coruja acordar, o macOS pede permissão de **Acessibilidade**.

### Windows e Linux

- **Windows**: [Windows_Coruja](https://github.com/RafaelRJesus/Windows_Coruja) (baixe o `Coruja.exe` em Releases)
- **Linux**: [Linux_Coruja](https://github.com/RafaelRJesus/Linux_Coruja)
