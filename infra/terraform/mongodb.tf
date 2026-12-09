# -----------------------------------------------------------------------------
# MongoDB autogestionado en EC2 (reemplazo de Amazon DocumentDB).
#
# NOTA Learner Lab: el permiso `rds:CreateDBInstance` esta denegado para
# DocumentDB (solo permite crear RDS PostgreSQL), por lo que no hay DocumentDB.
# Se crea UNA instancia EC2 en subred privada con MongoDB 7 + EBS persistente.
#
# - Un solo proceso MongoDB, dos bases de datos en el mismo cluster:
#     eventpass_ordenes  (ordenes-service)
#     eventpass_tickets  (tickets-service)
# - Autenticacion habilitada (`security.authorization`), usuario root.
# - Conexion solo desde los security groups de ordenes/tickets en el puerto 27017.
# - Connection strings (sin TLS, sin replicaSet, retryWrites=false) en Secrets
#   Manager; ver secrets.tf.
# -----------------------------------------------------------------------------

locals {
  mongodb_port        = 27017
  mongodb_db_ordenes  = "eventpass_ordenes"
  mongodb_db_tickets  = "eventpass_tickets"
  mongodb_master_user = var.docdb_master_user

  mongodb_connection_base = "mongodb://${var.docdb_master_user}:${urlencode(var.docdb_master_password)}@${aws_instance.mongodb.private_ip}:${local.mongodb_port}"

  # authSource=admin: el usuario se crea en la base `admin`; sin este parametro
  # el driver intenta autenticarse contra eventpass_ordenes/eventpass_tickets y
  # falla con UserNotFound.
  ordenes_mongodb_uri = "${local.mongodb_connection_base}/${local.mongodb_db_ordenes}?authSource=admin&retryWrites=false"
  tickets_mongodb_uri = "${local.mongodb_connection_base}/${local.mongodb_db_tickets}?authSource=admin&retryWrites=false"
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_security_group" "mongodb" {
  name        = "${local.name_prefix}-mongodb"
  description = "MongoDB EC2; inbound 27017 desde ordenes/tickets"
  vpc_id      = aws_vpc.eventos.id

  ingress {
    description     = "MongoDB from ordenes-service"
    from_port       = local.mongodb_port
    to_port         = local.mongodb_port
    protocol        = "tcp"
    security_groups = [aws_security_group.ordenes.id]
  }

  ingress {
    description     = "MongoDB from tickets-service"
    from_port       = local.mongodb_port
    to_port         = local.mongodb_port
    protocol        = "tcp"
    security_groups = [aws_security_group.tickets.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "mongodb" {
  ami           = data.aws_ami.al2023.id
  instance_type = "t3.small"
  subnet_id     = aws_subnet.private[0].id

  vpc_security_group_ids = [aws_security_group.mongodb.id]
  iam_instance_profile   = "LabInstanceProfile"

  associate_public_ip_address = false
  key_name                    = null

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail

    MONGO_USER='${var.docdb_master_user}'
    MONGO_PASS='${var.docdb_master_password}'
    MONGO_VERSION='7.0.28'
    MONGOSH_VERSION='2.5.1'

    # ------------------- binarios desde tarballs oficiales ----------------
    # El repo yum de MongoDB devuelve 404 intermitentes desde algunas redes,
    # por eso instalamos el tarball oficial (fastdl.mongodb.org).
    cd /tmp
    curl -fsSL --retry 5 -o mongodb.tgz \
      "https://fastdl.mongodb.org/linux/mongodb-linux-x86_64-amazon2023-$${MONGO_VERSION}.tgz"
    curl -fsSL --retry 5 -o mongosh.tgz \
      "https://downloads.mongodb.com/compass/mongosh-$${MONGOSH_VERSION}-linux-x64.tgz"

    rm -rf /opt/mongodb /opt/mongosh
    mkdir -p /opt/mongodb /opt/mongosh /data/db /var/log/mongodb
    tar -xzf mongodb.tgz -C /opt/mongodb --strip-components=1
    tar -xzf mongosh.tgz -C /opt/mongosh --strip-components=1
    ln -sf /opt/mongodb/bin/mongod /usr/local/bin/mongod
    ln -sf /opt/mongosh/bin/mongosh /usr/local/bin/mongosh

    getent group mongod >/dev/null || groupadd -r mongod
    id -u mongod >/dev/null 2>&1 || useradd -r -g mongod -s /sbin/nologin mongod
    chown -R mongod:mongod /data/db /var/log/mongodb

    # ------------------------- primer arranque (noauth) ---------------
    mongod --fork --logpath /var/log/mongodb/mongod.log --dbpath /data/db --bind_ip_all

    for i in $(seq 1 60); do
      if mongosh --quiet admin --eval 'db.runCommand({ ping: 1 }).ok' >/dev/null 2>&1; then
        break
      fi
      sleep 2
    done

    # ------------------------- usuario root ---------------------------
    mongosh --quiet admin --eval "if (db.getUser('$MONGO_USER') == null) { db.createUser({user: '$MONGO_USER', pwd: '$MONGO_PASS', roles:[{role:'root', db:'admin'}]}) }"
    mongosh --quiet admin --eval 'db.shutdownServer()' || true

    for i in $(seq 1 30); do
      if ! pgrep -x mongod >/dev/null 2>&1; then break; fi
      sleep 1
    done

    # El primer mongod corrio como root y creo el log como root; el servicio
    # systemd corre como `mongod`, asi que reajustamos duenos.
    chown -R mongod:mongod /data/db /var/log/mongodb

    # ------------------------- servicio systemd -----------------------
    cat > /etc/systemd/system/mongodb.service <<'UNIT'
    [Unit]
    Description=EventPass MongoDB
    After=network-online.target
    Wants=network-online.target

    [Service]
    User=mongod
    Group=mongod
    ExecStart=/opt/mongodb/bin/mongod --dbpath /data/db --bind_ip_all --auth --logpath /var/log/mongodb/mongod.log --logappend
    Restart=always
    LimitNOFILE=64000

    [Install]
    WantedBy=multi-user.target
    UNIT

    systemctl daemon-reload
    systemctl enable mongodb
    systemctl start mongodb

    for i in $(seq 1 60); do
      if mongosh --quiet "mongodb://$MONGO_USER:$MONGO_PASS@127.0.0.1:27017/admin" --eval 'db.runCommand({ ping: 1 }).ok' >/dev/null 2>&1; then
        break
      fi
      sleep 2
    done

    echo "mongodb-ready"
  EOT

  tags = {
    Name    = "${local.name_prefix}-mongodb"
    Service = "mongodb"
  }
}
