data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "eventos" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${local.name_prefix}-eventos"
  }
}

resource "aws_internet_gateway" "eventos" {
  vpc_id = aws_vpc.eventos.id

  tags = {
    Name = "${local.name_prefix}-eventos-igw"
  }
}

resource "aws_subnet" "public" {
  count = 2

  vpc_id                  = aws_vpc.eventos.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "${local.name_prefix}-eventos-public-${count.index + 1}"
  }
}

resource "aws_subnet" "private" {
  count = 2

  vpc_id            = aws_vpc.eventos.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name = "${local.name_prefix}-eventos-private-${count.index + 1}"
  }
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${local.name_prefix}-eventos-nat"
  }

  depends_on = [aws_internet_gateway.eventos]
}

resource "aws_nat_gateway" "eventos" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name = "${local.name_prefix}-eventos-nat"
  }

  depends_on = [aws_internet_gateway.eventos]
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.eventos.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.eventos.id
  }

  tags = {
    Name = "${local.name_prefix}-eventos-public"
  }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.eventos.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.eventos.id
  }

  tags = {
    Name = "${local.name_prefix}-eventos-private"
  }
}

resource "aws_route_table_association" "public" {
  count = 2

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count = 2

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}
