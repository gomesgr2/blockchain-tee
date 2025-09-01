# Makefile para Automação do Ambiente Docker
# ==========================================

# --- Definição dos Comandos (Targets) ---

include .env

export

run:
	@echo "=> Executando o contêiner..."
	docker run -it --env-file .env gabriel2011/environment-sgc:latest

test:
	@echo "=> Executando os testes..."
	docker run -it \
		-v $(LOCAL_FILE_PATH):$(TARGET_PATH) \
		-e TEE_NODE=$(TEE_NODE_IP) \
		-e DOCKER_TOKEN=$(DOCKER_TOKEN) \
		-e DOCKER_USERNAME=$(DOCKER_USERNAME) \
		$(DOCKER_IMAGE)