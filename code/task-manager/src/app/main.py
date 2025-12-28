import os
import asyncio
import json
import logging
import httpx
from fastapi import FastAPI, HTTPException
from fastapi.responses import RedirectResponse
from pydantic import BaseModel
from web3 import Web3
from typing import Dict, Any, Optional

logger = logging.getLogger("task_manager")
logging.basicConfig(level=logging.INFO)

# Configurações permanecem similares
TEE_ENDPOINTS = os.getenv("TEE_ENDPOINTS", "52.226.80.176:9090").split(",")
GANACHE_RPC = os.getenv("GANACHE_RPC", "http://18.223.172.239:8545")
CONTRACT_ADDR = os.getenv("CONTRACT_ADDR", "")
CONTRACT_ABI = os.getenv("CONTRACT_ABI", "[]")
ACCOUNT_INDEX = int(os.getenv("ACCOUNT_INDEX", "0"))
# Novo: Tempo máximo que o cliente espera por uma resposta local
LOCAL_TIMEOUT = float(os.getenv("LOCAL_TIMEOUT", "15.0"))
# Novo: comportamento de fallback: redirecionar o cliente para uma URL externa em vez de submeter nós mesmos
REDIRECT_ON_FULL = os.getenv("REDIRECT_ON_FULL", "false").lower() in ("1", "true", "yes")
BLOCKCHAIN_SUBMIT_URL = os.getenv("BLOCKCHAIN_SUBMIT_URL", "")

app = FastAPI()
w3 = Web3(Web3.HTTPProvider(GANACHE_RPC))

class Job(BaseModel):
    jobId: str
    fileUrl: str
    meta: Dict[str, Any] = {}

async def probe_available_tee(timeout: float = 0.8) -> Optional[str]:
    """Tenta abrir conexão TCP curta com cada TEE e retorna o endpoint disponível (host:port) ou None."""
    for ep in TEE_ENDPOINTS:
        try:
            host, port = ep.split(":")
            coro = asyncio.open_connection(host, int(port))
            reader, writer = await asyncio.wait_for(coro, timeout=timeout)
            # conexão estabelecida; encerra imediatamente e sinaliza disponibilidade
            writer.close()
            try:
                await writer.wait_closed()
            except Exception:
                pass
            logger.debug("TEE disponível: %s", ep)
            return ep
        except Exception as e:
            logger.debug("Probe TEE %s falhou: %s", ep, e)
            continue
    return None


async def process_local_tee(job: Job, selected_ep: str) -> bool:
    """Envia o conteúdo do job para o endpoint TEE selecionado (host:port)."""
    host, port = selected_ep.split(":")
    async with httpx.AsyncClient(timeout=10) as client:
        resp = await client.get(job.fileUrl)
        resp.raise_for_status()
        content = resp.content
        chunks = [content[i:i+4096] for i in range(0, len(content), 4096)]

    reader, writer = await asyncio.open_connection(host, int(port))
    try:
        header = f"BEGIN#{job.jobId}##".encode("utf-8")
        footer = "#END_OF_TRANSMISSION#".encode("utf-8")
        writer.write(header)
        for c in chunks:
            writer.write(c)
        writer.write(footer)
        await writer.drain()

        # Aguarda confirmação de recebimento da TEE
        try:
            await asyncio.wait_for(reader.read(1024), timeout=5.0)
        except asyncio.TimeoutError:
            logger.warning("Sem confirmação da TEE %s após envio do job %s", selected_ep, job.jobId)
        return True
    finally:
        writer.close()
        await writer.wait_closed()

def submit_to_blockchain_sync(url: str):
    """ Envio síncrono para a blockchain """
    contract = w3.eth.contract(address=CONTRACT_ADDR, abi=json.loads(CONTRACT_ABI))
    acct = w3.eth.accounts[ACCOUNT_INDEX]
    tx_hash = contract.functions.submitJob(url).transact({"from": acct})
    return w3.to_hex(tx_hash)

@app.post("/job")
async def submit_job(job: Job):
    """
    Endpoint com Backpressure: 
    Tenta processar local. Se não conseguir, envia para blockchain antes de responder.
    """
    try:
        # 1) Probing: pergunta às TEEs se aguentam mais um
        selected = await asyncio.wait_for(probe_available_tee(), timeout=LOCAL_TIMEOUT)
        if selected:
            logger.info("Enviando job %s para TEE %s", job.jobId, selected)
            # envia o conteúdo e espera resposta dentro do mesmo limite
            await asyncio.wait_for(process_local_tee(job, selected), timeout=LOCAL_TIMEOUT)
            return {
                "jobId": job.jobId,
                "status": "success_local",
                "provider": "TEE_CLUSTER",
                "tee": selected
            }

        # Nenhuma TEE disponível
        logger.info("Nenhuma TEE disponível para job %s", job.jobId)
        if REDIRECT_ON_FULL and BLOCKCHAIN_SUBMIT_URL:
            # responde com redirect 307 para a URL de submissão
            logger.info("Respondendo com 307 redirect para %s", BLOCKCHAIN_SUBMIT_URL)
            return RedirectResponse(url=BLOCKCHAIN_SUBMIT_URL, status_code=307)

        # fallback: submeter sincronamente para a blockchain
        logger.info("Fallback: Enviando Job %s para a Blockchain.", job.jobId)
        tx_hash = submit_to_blockchain_sync(job.fileUrl)
        return {
            "jobId": job.jobId,
            "status": "sent_to_blockchain",
            "tx_hash": tx_hash,
            "info": "Local resources exhausted"
        }

    except asyncio.TimeoutError:
        # timeout geral de espera pelo probe/processamento
        logger.warning("Timeout ao processar job %s localmente; fallback para blockchain", job.jobId)
        if REDIRECT_ON_FULL and BLOCKCHAIN_SUBMIT_URL:
            return RedirectResponse(url=BLOCKCHAIN_SUBMIT_URL, status_code=307)
        tx_hash = submit_to_blockchain_sync(job.fileUrl)
        return {"status": "sent_to_blockchain", "tx_hash": tx_hash, "reason": "timeout"}
    except Exception as e:
        logger.exception("Erro ao processar job %s: %s", job.jobId, e)
        raise HTTPException(status_code=500, detail=str(e))