package io.github.roony11_1.tickets.core.application.service;

import java.util.List;
import java.util.stream.IntStream;

import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.domain.exception.TicketInvalidoException;
import io.github.roony11_1.tickets.core.domain.models.Ticket;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor 
public class TicketService
{
    public Uni<List<Ticket>> emitirTickets(OrdenCreadaEvent evento) 
    {
        validar(evento);

        List<Ticket> tickets = evento.items().stream()
            .flatMap(item -> IntStream.range(0, item.cantidad())
                .mapToObj(i -> Ticket.crear(
                    evento.ordenId(),
                    evento.eventoId(),
                    item.tipoEntradaId()
                ))
            )
            .toList();

        return Uni.createFrom().item(tickets); 
    }

    private void validar(OrdenCreadaEvent evento)
    {
        if (evento == null)
            throw new TicketInvalidoException("evento es obligatorio");

        if (evento.ordenId() == null || evento.ordenId().isBlank())
            throw new TicketInvalidoException("ordenId es obligatorio");
        
        if (evento.items() == null || evento.items().isEmpty())
            throw new TicketInvalidoException("el evento debe traer al menos un item");
    }
}
