package io.github.roony11_1.tickets.infrastructure.persistence.mongo;

import java.util.List;
import java.util.Optional;

import org.bson.types.ObjectId;

import io.github.roony11_1.tickets.core.domain.models.Ticket;
import io.github.roony11_1.tickets.core.domain.models.TicketEstado;
import io.github.roony11_1.tickets.core.domain.repository.ITicketRepository;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped 
@RequiredArgsConstructor 
public class TicketMongoAdapter implements ITicketRepository
{
    private final TicketMongoRepository repository;

    @Override
    public Uni<Ticket> guardar(Ticket ticket)
    {
        if (ticket.getId() != null)
            return actualizar(ticket);

        TicketDocument d = new TicketDocument();

        d.codigo = ticket.getCodigo();
        d.ordenId = ticket.getOrdenId();
        d.eventoId = ticket.getEventoId();
        d.tipoEntradaId = ticket.getTipoEntradaId();
        d.estado = ticket.getEstado().name();
        d.createdAt = ticket.getCreatedAt();

        return repository.persist(d)
            .replaceWith(() -> aDominio(d));
    }

    private Uni<Ticket> actualizar(Ticket ticket)
    {
        return repository.findById(new ObjectId(ticket.getId()))
            .onItem()
            .ifNull()
            .failWith(() -> new IllegalStateException("documento de ticket inexistente: " + ticket.getId()))
            .onItem()
            .transformToUni(document ->
            {
                document.codigo = ticket.getCodigo();
                document.ordenId = ticket.getOrdenId();
                document.eventoId = ticket.getEventoId();
                document.tipoEntradaId = ticket.getTipoEntradaId();
                document.estado = ticket.getEstado().name();
                document.createdAt = ticket.getCreatedAt();

                return repository.update(document)
                    .replaceWith(() -> aDominio(document));
            });
    }

    @Override
    public Uni<Optional<Ticket>> buscarPorId(String id)
    {
        final ObjectId ticketId;

        try
        {
            ticketId = new ObjectId(id);
        }
        catch (IllegalArgumentException e)
        {
            return Uni.createFrom()
                .item(Optional.empty());
        }

        return repository.findById(ticketId)
            .map(Optional::ofNullable)
            .map(opt -> opt.map(this::aDominio));
    }

    @Override
    public Uni<List<Ticket>> buscarPorOrden(String ordenId)
    {
        return repository.buscarPorOrden(ordenId)
            .map(tickets -> 
            {
                return tickets.stream()
                    .map(this::aDominio)
                    .toList();
            });
    }

    @Override
    public Uni<Optional<Ticket>> buscarPorCodigo(String codigo)
    {
        return repository.buscarPorCodigo(codigo)
            .map(opt -> opt.map(this::aDominio));
    }

    private Ticket aDominio(TicketDocument d)
    {
        return Ticket.rehidratar(
            d.id.toString(), d.codigo, d.ordenId, d.eventoId,
            d.tipoEntradaId, TicketEstado.valueOf(d.estado), d.createdAt);
    }
}
