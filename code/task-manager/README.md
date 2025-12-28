Task Manager (prova de conceito)

Este diretório contém um scaffold minimal de um Task Manager genérico que:

- Recebe jobs via HTTP POST /job
- Enfileira em memória (asyncio.Queue)
- Tenta enviar jobs para TEEs via conexão TCP (porta 9090)
- Faz fallback para a blockchain (RPC) chamando o contrato submitJob quando a fila estiver cheia ou TEE indisponível

Arquivos:
- `src/app/main.py`: aplicação FastAPI
- `requirements.txt`: dependências Python
- `Dockerfile`: imagem para rodar a aplicação
- `docker-compose.yml`: exemplo para rodar localmente
- `.env.example`: variáveis de ambiente

Use como ponto de partida para desenvolver a versão com Redis/Celery e segurança.

Como rodar localmente (com mock TEE e Ganache)

1. Copie `.env.example` para `.env` e ajuste variáveis se necessário.

2. Suba os serviços via docker-compose:

```bash
cd blockchain-tee/task-manager
docker compose up --build
```

3. Teste um envio de job (exemplo usando curl):

```bash
curl -X POST http://localhost:8000/job \
	-H "Content-Type: application/json" \
	-d '{"jobId":"1","fileUrl":"https://example.com/smallfile.txt"}' -v
```

Configuração importante para Backpressure

- `REDIRECT_ON_FULL=true` e `BLOCKCHAIN_SUBMIT_URL` apontando para um endpoint que aceite jobs fará com que o Task Manager responda com 307 quando as TEEs estiverem saturadas.
- se `REDIRECT_ON_FULL=false` (padrão), o TM tentará submeter sincronamente para o contrato via RPC (requer `CONTRACT_ADDR` e `CONTRACT_ABI`).

