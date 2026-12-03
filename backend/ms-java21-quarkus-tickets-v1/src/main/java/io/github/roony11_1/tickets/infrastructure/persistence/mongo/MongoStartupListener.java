package io.github.roony11_1.tickets.infrastructure.persistence.mongo;

import io.quarkus.logging.Log;
import io.quarkus.runtime.StartupEvent;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import lombok.RequiredArgsConstructor;

@ApplicationScoped 
@RequiredArgsConstructor 
public class MongoStartupListener 
{
    private final TicketMongoRepository ticketMongoRepository;

    void onStart(@Observes StartupEvent startupEvent)
    {
        ticketMongoRepository.crearIndices()
            .subscribe()
            .with(
                success -> Log.info("Índices MongoDB creados"),
                failure -> Log.error("Error creando índices MongoDB", failure)
            );
    }
}
