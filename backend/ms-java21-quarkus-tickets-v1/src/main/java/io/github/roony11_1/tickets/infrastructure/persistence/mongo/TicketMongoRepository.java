package io.github.roony11_1.tickets.infrastructure.persistence.mongo;

import java.util.List;
import java.util.Optional;

import com.mongodb.client.model.IndexOptions;
import com.mongodb.client.model.Indexes;

import io.quarkus.mongodb.panache.reactive.ReactivePanacheMongoRepository;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;

@ApplicationScoped
public class TicketMongoRepository implements ReactivePanacheMongoRepository<TicketDocument>
{
    Uni<Void> crearIndices()
    {
        return mongoCollection()
            .createIndex(
                Indexes.ascending("codigo"),
                new IndexOptions().unique(true)
            )
            .replaceWithVoid();
    }

    public Uni<List<TicketDocument>> buscarPorOrden(String ordenId)
    {
        return find("ordenId", ordenId).list();
    }

    public Uni<Optional<TicketDocument>> buscarPorCodigo(String codigo)
    {
        return find("codigo", codigo).firstResultOptional();
    }
}