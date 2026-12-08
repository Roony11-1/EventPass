package io.github.roony11_1.tickets.core.application.usecase;

import java.time.Instant;

import io.github.roony11_1.tickets.core.application.event.ITicketEmitidosPublisher;
import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.tickets.core.domain.OrdenCreadaProcesor;
import io.quarkus.arc.profile.UnlessBuildProfile;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

// La Lambda nativa reutiliza el dominio/procesador pero publica con SqsClient.
@UnlessBuildProfile("lambda")
@ApplicationScoped
@RequiredArgsConstructor
public class ProcesarOrdenCreadaUseCase
{
    private final OrdenCreadaProcesor procesor;
    private final ITicketEmitidosPublisher publisher;

    public Uni<Void> procesar(OrdenCreadaEvent evento)
    {
        return Uni.createFrom().item(() -> procesor.procesar(evento))
            .onItem().transformToUni(tickets ->
            {
                if (tickets.isEmpty())
                    return Uni.createFrom().voidItem();

                var salida = new TicketsEmitidosEvent(
                    evento.ordenId(),
                    evento.eventoId(),
                    tickets,
                    Instant.now()
                );

                // publisher ya devuelve Uni<Void>; no envolver en completionStage
                return publisher.publicar(salida);
            });
    }
}