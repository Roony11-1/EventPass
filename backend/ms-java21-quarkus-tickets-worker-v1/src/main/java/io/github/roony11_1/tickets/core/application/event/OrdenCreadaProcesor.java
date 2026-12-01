package io.github.roony11_1.tickets.core.application.event;

import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;

import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;

@ApplicationScoped
public class OrdenCreadaProcesor
{
    public Uni<List<TicketsEmitidosEvent.TicketEmitido>> procesar(OrdenCreadaEvent ordenCreadaEvent)
    {
        validar(ordenCreadaEvent);

        List<TicketsEmitidosEvent.TicketEmitido> tickets = ordenCreadaEvent.items().stream()
            .flatMap(item -> IntStream.range(0, item.cantidad())
                .mapToObj(i -> new TicketsEmitidosEvent.TicketEmitido(
                    UUID.randomUUID().toString(),
                    item.tipoEntradaId()
                )))
            .toList();

        return Uni.createFrom().item(tickets);
    }

    private void validar(OrdenCreadaEvent evento)
    {
        if (evento == null)
            throw new IllegalArgumentException("evento es obligatorio");

        if (evento.ordenId() == null || evento.ordenId().isBlank())
            throw new IllegalArgumentException("ordenId es obligatorio");

        if (evento.eventoId() <= 0)
            throw new IllegalArgumentException("eventoId debe ser > 0");

        if (evento.items() == null || evento.items().isEmpty())
            throw new IllegalArgumentException("el evento debe traer al menos un item");

        evento.items().forEach(item ->
        {
            if (item.cantidad() <= 0)
                throw new IllegalArgumentException("cantidad debe ser > 0");

            if (item.tipoEntradaId() <= 0)
                throw new IllegalArgumentException("tipoEntradaId debe ser > 0");
        });
    }
}
