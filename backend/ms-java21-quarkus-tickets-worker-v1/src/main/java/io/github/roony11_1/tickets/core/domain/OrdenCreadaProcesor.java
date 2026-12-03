package io.github.roony11_1.tickets.core.domain;

import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;

import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import jakarta.enterprise.context.ApplicationScoped;

@ApplicationScoped
public class OrdenCreadaProcesor
{
    /**
     * Genera los tickets a partir de los items de la orden.
     * Solo valida reglas de negocio; la estructura del mensaje ya se validó en el adaptador de entrada.
     */
    public List<TicketsEmitidosEvent.TicketEmitido> procesar(OrdenCreadaEvent ordenCreadaEvent)
    {
        validarReglasDeNegocio(ordenCreadaEvent);

        return ordenCreadaEvent.items().stream()
            .flatMap(item -> IntStream.range(0, item.cantidad())
                .mapToObj(i -> new TicketsEmitidosEvent.TicketEmitido(
                    UUID.randomUUID().toString(),
                    item.tipoEntradaId()
                )))
            .toList();
    }

    private void validarReglasDeNegocio(OrdenCreadaEvent evento)
    {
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