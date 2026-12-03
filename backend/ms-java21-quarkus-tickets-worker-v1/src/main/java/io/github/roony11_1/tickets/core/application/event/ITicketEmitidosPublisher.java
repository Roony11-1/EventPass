package io.github.roony11_1.tickets.core.application.event;

import io.smallrye.mutiny.Uni;

public interface ITicketEmitidosPublisher
{
    Uni<Void> publicar(TicketsEmitidosEvent evento);
}
