package io.github.roony11_1.tickets.infrastructure.messaging.rabbitmq;

import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Incoming;
import org.eclipse.microprofile.reactive.messaging.Message;

import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.tickets.core.application.service.TicketService;
import io.smallrye.common.annotation.Blocking;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor
public class TicketsEmitidosConsumer
{
    private final TicketService ticketService;

    @Incoming("tickets-emitidos-in")
    @Blocking
    public CompletionStage<Void> consumir(Message<TicketsEmitidosEvent> mensaje)
    {
        try
        {
            final TicketsEmitidosEvent evento = mensaje.getPayload();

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
            return mensaje.nack(e);
        }
    }
}
