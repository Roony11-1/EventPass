# Despliega el stack de EventPass en el cluster Swarm local.
# Uso (desde la raiz del repo): powershell -ExecutionPolicy Bypass -File .\swarm\deploy-stack.ps1

Write-Host "Copiando el stack al manager..."
docker cp .\swarm\docker-stack.yml manager:/docker-stack.yml

Write-Host "Desplegando el stack eventpass..."
docker exec manager docker stack deploy -c /docker-stack.yml eventpass

Write-Host ""
Write-Host "Servicios (las replicas tardan unos minutos en estar 2/2 mientras los nodos bajan las imagenes):"
docker exec manager docker service ls