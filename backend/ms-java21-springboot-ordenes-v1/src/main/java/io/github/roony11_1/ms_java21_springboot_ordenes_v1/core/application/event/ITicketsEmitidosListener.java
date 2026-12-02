package io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event;

public interface ITicketsEmitidosListener 
{
    void consumir(byte[] payload);
}
