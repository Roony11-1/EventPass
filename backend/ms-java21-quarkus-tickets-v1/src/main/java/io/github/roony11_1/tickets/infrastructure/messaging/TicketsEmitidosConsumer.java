package io.github.roony11_1.tickets.infrastructure.messaging;

import java.io.IOException;
import java.util.List;
import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Incoming;
import org.eclipse.microprofile.reactive.messaging.Message;
import org.jboss.logging.Logger;

import com.fasterxml.jackson.databind.ObjectMapper;

import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.tickets.core.application.service.TicketService;
import io.smallrye.mutiny.Multi;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor
public class TicketsEmitidosConsumer
{
    private static final Logger LOG = Logger.getLogger(TicketsEmitidosConsumer.class);

    private final TicketService ticketService;
    private final ObjectMapper objectMapper;

    // RabbitMQ entrega el cuerpo como byte[]; SQS lo entrega como String.
    // Se acepta Message<?> y se convierte segun el tipo real.
    @Incoming("tickets-emitidos-in")
    public CompletionStage<Void> consumir(Message<?> mensaje)
    {
        final TicketsEmitidosEvent evento;

        try
        {
            Object payload = mensaje.getPayload();

            if (payload instanceof byte[] bytes)
                evento = objectMapper.readValue(bytes, TicketsEmitidosEvent.class);
            else
                evento = objectMapper.readValue(String.valueOf(payload), TicketsEmitidosEvent.class);

            if (evento == null)
                throw new IllegalArgumentException("Evento vacío");
        }
        catch (IOException | RuntimeException e)
        {
            LOG.error("JSON inválido en tickets.emitidos", e);
            return mensaje.nack(e);
        }

        var tickets = evento.tickets() != null ? evento.tickets() : List.<TicketsEmitidosEvent.TicketEmitido>of();

        Uni<Void> procesamiento = Multi.createFrom()
            .iterable(tickets)
            .onItem()
            .transformToUniAndConcatenate(ticket -> ticketService
                .registrarTicketEmitido(ticket.codigo(), evento.ordenId(), evento.eventoId(), ticket.tipoEntradaId(), evento.emittedAt()) )
            .collect()
            .asList()
            .replaceWithVoid();

        return procesamiento
            .onItem()
            .transformToUni(procesados -> Uni.createFrom().completionStage(mensaje.ack()))
            .onFailure()
            .recoverWithUni(e -> Uni.createFrom().completionStage(mensaje.nack(e)))
            .subscribeAsCompletionStage();
    }
}