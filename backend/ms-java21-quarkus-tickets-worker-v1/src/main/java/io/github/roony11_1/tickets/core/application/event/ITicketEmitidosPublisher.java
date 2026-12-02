package io.github.roony11_1.tickets.core.application.event;

import java.util.concurrent.CompletionStage;

public interface ITicketEmitidosPublisher 
{
    CompletionStage<Void> publicar(TicketsEmitidosEvent evento);
}
