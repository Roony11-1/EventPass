package io.github.roony11_1.tickets.infrastructure.messaging.rabbitmq;

import java.io.IOException;
import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Incoming;
import org.eclipse.microprofile.reactive.messaging.Message;
import org.jboss.logging.Logger;

import com.fasterxml.jackson.databind.ObjectMapper;

import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.tickets.core.application.service.TicketService;
import io.smallrye.common.annotation.Blocking;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor
public class TicketsEmitidosConsumer
{
    private static final Logger LOG = Logger.getLogger(TicketsEmitidosConsumer.class);

    private final TicketService ticketService;
    private final ObjectMapper objectMapper;

    @Incoming("tickets-emitidos-in")
    @Blocking
    public CompletionStage<Void> consumir(Message<byte[]> mensaje)
    {
        final TicketsEmitidosEvent evento;

        try
        {
            evento = objectMapper.readValue(mensaje.getPayload(), TicketsEmitidosEvent.class);
        }
        catch (IOException e)
        {
            LOG.error("JSON inválido en tickets.emitidos", e);
            return mensaje.nack(e);
        }

        try
        {
            if (evento != null && evento.tickets() != null)
            {
                evento.tickets().stream()
                    .forEach(ticket -> ticketService.registrarTicketEmitido(
                        ticket.codigo(),
                        evento.ordenId(),
                        evento.eventoId(),
                        ticket.tipoEntradaId(),
                        evento.emittedAt()
                    ));
            }

            return mensaje.ack();
        }
        catch (Exception e)
        {
            LOG.error("Fallo persistiendo tickets.emitidos", e);
            return mensaje.nack(e);
        }
    }
}
