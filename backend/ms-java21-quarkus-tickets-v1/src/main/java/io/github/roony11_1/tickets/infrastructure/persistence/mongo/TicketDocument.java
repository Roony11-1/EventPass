package io.github.roony11_1.tickets.infrastructure.persistence.mongo;

import java.time.Instant;

import org.bson.codecs.pojo.annotations.BsonId;
import org.bson.types.ObjectId;

import io.quarkus.mongodb.panache.common.MongoEntity;

@MongoEntity(collection = "tickets")
public class TicketDocument
{
    @BsonId
    public ObjectId id;

    public String codigo;
    public String ordenId;
    public long eventoId;
    public long tipoEntradaId;
    public String estado;
    public Instant createdAt;
}
