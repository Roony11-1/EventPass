package io.github.roony11_1.tickets.api.resource;

import java.util.List;
import java.util.function.Function;

import io.github.roony11_1.tickets.api.dto.TicketResponse;
import io.github.roony11_1.tickets.core.application.service.TicketService;
import io.github.roony11_1.tickets.core.domain.models.Ticket;
import io.smallrye.mutiny.Uni;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import lombok.RequiredArgsConstructor;

@Path("/api/v1/tickets")
@Produces(MediaType.APPLICATION_JSON)
@RequiredArgsConstructor 
public class TicketResource 
{
    private final TicketService ticketService;

    private final Function<Ticket, TicketResponse> mapper = ticket -> TicketResponse.builder()
        .id(ticket.getId())
        .codigo(ticket.getCodigo())
        .ordenId(ticket.getOrdenId())
        .eventoId(ticket.getEventoId())
        .tipoEntradaId(ticket.getTipoEntradaId())
        .estado(ticket.getEstado())
        .createdAt(ticket.getCreatedAt())
        .build();

    @GET 
    @Path("/{id}")
    public Uni<TicketResponse> buscarPorId(@PathParam("id") String id)
    {
        return ticketService.buscarPorId(id)
            .map(mapper::apply);
    }

    @GET 
    @Path("/por-codigo/{codigo}")
    public Uni<TicketResponse> buscarPorCodigo(@PathParam("codigo") String codigo)
    {
        return ticketService.buscarPorCodigo(codigo)
            .map(mapper::apply);
    }

    @GET
    @Path("/por-orden/{ordenId}")
    public Uni<List<TicketResponse>> buscarPorOrden(@PathParam("ordenId") String ordenId)
    {
        return ticketService.buscarPorOrden(ordenId)
            .map(tickets -> tickets.stream()
                .map(mapper::apply)
                .toList());
    }

    @POST
    @Path("/{codigo}/validar")
    public Uni<TicketResponse> validar(@PathParam("codigo") String codigo)
    {
        return ticketService.validarTicket(codigo)
            .map(mapper::apply);
    }

}
