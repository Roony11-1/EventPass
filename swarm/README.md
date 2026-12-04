# Docker Swarm local – EventPass

Clúster Swarm de 3 nodos (1 manager + 2 workers) sobre un solo PC. Cada nodo es un
contenedor docker-in-docker (`docker:27-dind`), y el stack se despliega sobre ellos
con imágenes publicadas en GHCR por el workflow `docker-publish.yml`.

## Requisitos

- Docker Desktop encendido (motor Linux)
- Unos 8 GB de RAM libres
- Todos los comandos se ejecutan desde la **raíz del repo EventPass**

## Archivos

| Archivo | Qué hace |
|---|---|
| `init-swarm.ps1` | Crea la red, levanta los nodos, inicia el Swarm en el manager y une los workers |
| `docker-stack.yml` | Definición del stack: 10 servicios, réplicas, red overlay y volúmenes |
| `deploy-stack.ps1` | Copia el stack al manager y lo despliega |

## Puesta en marcha

```powershell
powershell -ExecutionPolicy Bypass -File .\swarm\init-swarm.ps1
powershell -ExecutionPolicy Bypass -File .\swarm\deploy-stack.ps1
```

Ver el estado (las réplicas tardan unos minutos en llegar a `2/2`):

```powershell
docker exec manager docker node ls
docker exec manager docker service ls
```

Probar el gateway (se publica en `localhost:8080`):

```powershell
curl.exe -i http://localhost:8080/api/eventos
```

## Añadir nodos

### Worker

1. Obtener el token y la IP del manager:

   ```powershell
   docker exec manager docker swarm join-token worker
   ```

2. Levantar un nodo nuevo y unirlo con el comando que mostró el paso anterior:

   ```powershell
   docker run -d --privileged --name worker3 --hostname worker3 --network swarmnet -e DOCKER_TLS_CERTDIR= docker:27-dind
   docker exec worker3 docker swarm join --token <TOKEN> <IP_MANAGER>:2377
   ```

### Manager adicional

```powershell
docker exec manager docker swarm join-token manager
```

El token resultante se usa igual que el de worker, pero en un nodo que se quiera sumar como manager.

## Escalar un servicio

```powershell
docker exec manager docker service scale eventpass_eventos-service=4
docker exec manager docker service ps eventpass_eventos-service
docker exec manager docker service scale eventpass_eventos-service=2
```

## Decisiones de diseño

- **Bases de datos y RabbitMQ:** 1 réplica fijada al manager (`placement`), porque guardan datos en un volumen y no se pueden repartir entre nodos.
- **Servicios sin estado:** 2 réplicas repartidas entre los nodos, para disponibilidad y escalabilidad.
- **`update_config`:** actualización de a una réplica, para no cortar el servicio.
- **`restart_policy`:** Swarm ignora `depends_on`, así que cada servicio reintenta hasta que sus dependencias estén listas.
- **Red overlay `eventpass`:** los servicios se encuentran por nombre (DNS interno de Swarm).

## Limpieza

```powershell
docker rm -f manager worker1 worker2
docker network rm swarmnet
```