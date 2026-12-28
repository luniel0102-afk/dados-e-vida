DADOS E VIDA — EDIÇÃO NOCTURNA

O que foi atualizado
- Interface redesenhada com tema escuro, painéis mais limpos e melhor hierarquia visual.
- Fundo feito a partir dos dois vídeos enviados (estrelas + olhos), em uma imagem estática para evitar piscadas e travamentos: fundo_mesa.png.
- Em batalha, o Mestre pode definir cada personagem dele como Manual ou IA automática.
- A IA prioriza cura quando um aliado está bastante ferido; caso contrário, usa uma habilidade de dano disponível ou um ataque comum.
- O painel de dados agora é baseado em tipos de dado e quantidade. O campo de bônus e a aplicação de valor fixo ficam disponíveis apenas para o Mestre.
- Jogadores só podem propor habilidades com valores em dados; valores fixos e efeitos que dependem de números diretos ficam sob configuração do Mestre.

COMO ATUALIZAR
1. Publique/substitua os arquivos do site pela pasta deste pacote, mantendo config.js com os dados atuais do seu Supabase.
2. No Supabase, abra SQL Editor e execute o conteúdo de atualizar16.sql.
3. Recarregue o site. Em uma batalha em equipes, o Mestre verá o painel “Controle dos personagens do Mestre” e poderá escolher Manual ou IA automática para cada personagem próprio.

OBSERVAÇÃO SOBRE A IA
A IA é executada no navegador do Mestre e usa a mesma função de batalha já existente. Portanto, o navegador do Mestre precisa estar conectado/aberto para que os personagens em modo IA façam suas escolhas. O resultado final da ação continua sendo processado pelo banco, como no combate manual.
