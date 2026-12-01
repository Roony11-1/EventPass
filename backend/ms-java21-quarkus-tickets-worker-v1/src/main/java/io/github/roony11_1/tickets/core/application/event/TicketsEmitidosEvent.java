package io.github.roony11_1.tickets.core.application.event;

import java.time.Instant;
import java.util.List;

import io.quarkus.runtime.annotations.RegisterForReflection;

@RegisterForReflection
public record TicketsEmitidosEvent(
    String ordenId,
    long eventoId,
    List<TicketEmitido> tickets,
    Instant emittedAt)
{
    @RegisterForReflection 
    public record TicketEmitido(
        String codigo,
        long tipoEntradaId) 
    {
    }


}
