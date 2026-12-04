# Site de demonstração — chat web do Sebs CRM

Página estática (um único `index.html`, sem build e sem marca d'água) de uma transportadora
fictícia, "Rota Sul Logística", com o chat web do Sebs CRM embutido. Serve para mostrar ao cliente
o fluxo completo: visitante pede orçamento no site → contato e conversa no CRM → lead no funil.

## Configurar

No topo do `index.html`, bloco `DEMO_CONFIG`:

| Campo | O que é |
| --- | --- |
| `nomeEmpresa`, `slogan`, `telefone`, `email` | Textos da página |
| `corPrimaria`, `corDestaque` | Cores da página |
| `crmUrl` | Endereço do Sebs CRM, sem barra no final |
| `websiteToken` | Token da caixa de entrada do tipo Website |

O token fica em **Configurações → Caixas de entrada → (caixa Website) → Configuração**, no script
de instalação (`websiteToken: '...'`). A cor e o texto de boas-vindas do chat vêm da própria caixa.

Sem editar o arquivo, dá para trocar a caixa pela URL:

```
index.html?token=TOKEN_DA_CAIXA&crm=https://crm.cliente.com
```

## O que a página faz com o chat

- Botões "Fale conosco" e "Conversar agora" abrem o chat (`$chatwoot.toggle('open')`).
- O formulário de orçamento identifica o visitante (`$chatwoot.setUser`) com nome, e-mail,
  telefone (convertido para +55…) e empresa, e grava origem, destino e tipo de carga como
  atributos do contato (`setCustomAttributes`). Depois abre o chat.
- Quando o visitante manda a primeira mensagem, a conversa nasce no CRM e vira um lead no funil
  ligado à caixa (botão **Canais** no quadro do Kanban), na etapa de entrada escolhida.

## Rodar localmente

O CRM precisa do SDK do widget compilado (uma vez):

```
docker compose exec vite pnpm build:sdk
```

Depois sirva a pasta em qualquer servidor estático, por exemplo:

```
python -m http.server 8080 --directory demo/site-exemplo
```

e abra `http://localhost:8080/?token=TOKEN_DA_CAIXA`.

## Publicar para o cliente ver

Qualquer hospedagem estática serve (Netlify Drop, Vercel, GitHub Pages): suba só o `index.html`.
O `crmUrl` precisa ser um endereço público do CRM (com HTTPS, se o site estiver em HTTPS).
Se a caixa tiver **domínios permitidos** configurados, inclua o domínio do site de demonstração.
