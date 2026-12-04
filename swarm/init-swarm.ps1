# Crea un cluster Docker Swarm local: 1 manager + 2 workers.
# Cada nodo es un contenedor docker-in-docker (docker:27-dind).
# Uso (desde la raiz del repo): powershell -ExecutionPolicy Bypass -File .\swarm\init-swarm.ps1

$nodos = @("manager", "worker1", "worker2")
$red = "swarmnet"

Write-Host "Limpiando restos de ejecuciones anteriores..."
foreach ($n in $nodos) { docker rm -f $n 2>$null | Out-Null }
docker network rm $red 2>$null | Out-Null

Write-Host "Creando red $red..."
docker network create $red | Out-Null

Write-Host "Levantando nodos..."
docker run -d --privileged --name manager --hostname manager --network $red `
  -e DOCKER_TLS_CERTDIR= -p 8080:8080 docker:27-dind | Out-Null
docker run -d --privileged --name worker1 --hostname worker1 --network $red `
  -e DOCKER_TLS_CERTDIR= docker:27-dind | Out-Null
docker run -d --privileged --name worker2 --hostname worker2 --network $red `
  -e DOCKER_TLS_CERTDIR= docker:27-dind | Out-Null

foreach ($n in $nodos) {
    Write-Host "Esperando el motor Docker de $n..."
    do {
        Start-Sleep -Seconds 2
        docker exec $n docker info *> $null
    } while ($LASTEXITCODE -ne 0)
}

# El manager solo esta en una red, asi que basta con recorrer sus redes.
$ip = docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' manager

Write-Host "Iniciando Swarm en el manager ($ip)..."
docker exec manager docker swarm init --advertise-addr $ip | Out-Null

$token = docker exec manager docker swarm join-token -q worker

foreach ($w in @("worker1", "worker2")) {
    Write-Host "Uniendo $w como worker..."
    docker exec $w docker swarm join --token $token "${ip}:2377"
}

Write-Host ""
Write-Host "Cluster listo:"
docker exec manager docker node ls